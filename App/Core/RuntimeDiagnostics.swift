#if DEBUG
import Foundation

extension AppStore {
    /// Sustained read-only account check. Leaves successful playback running.
    func verifyContinuousPlayback() async {
        guard isAuthenticated else { writePlaybackReport("BLOCKED: account not restored on this device"); return }
        selectedSection = .search; selectedPlaylist = nil; searchQuery = "莫扎特"
        writePlaybackReport("CHECKING: continuous playback; searching permitted tracks")
        await search()
        let candidates = Array(searchResults.filter { !$0.requiresVIP && $0.duration >= 200 }.prefix(3))
        guard !candidates.isEmpty else { writePlaybackReport("BLOCKED: no standard tracks long enough for sustained check"); return }
        for track in candidates {
            await play(track, context: [track])
            let startupDeadline = Date().addingTimeInterval(45)
            while !player.isPlaying, player.errorMessage == nil, Date() < startupDeadline, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            if !player.isPlaying { continue }
            let start = Date()
            let startingPosition = player.position
            var lastProgress = Date()
            var previousPosition = player.position
            while Date().timeIntervalSince(start) < 180, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard isAuthenticated, player.currentTrack?.id == track.id else {
                    writePlaybackReport("CANCELLED: account or selected track changed during observation")
                    return
                }
                if player.position > previousPosition + 0.1 {
                    lastProgress = Date(); previousPosition = player.position
                }
                let elapsed = Int(Date().timeIntervalSince(start))
                writePlaybackReport("CHECKING: elapsed=\(elapsed)s \(player.playbackDiagnosticSummary)")
                if player.errorMessage != nil || Date().timeIntervalSince(lastProgress) > 20 {
                    writePlaybackReport("FAIL: playback stopped advancing after \(elapsed)s; \(player.playbackDiagnosticSummary)")
                    showNowPlaying = true
                    return
                }
            }
            guard !Task.isCancelled else { return }
            guard isAuthenticated, player.currentTrack?.id == track.id, player.isPlaying,
                  player.position - startingPosition >= 175 else {
                writePlaybackReport("FAIL: insufficient playback progress in 180 seconds; \(player.playbackDiagnosticSummary)")
                showNowPlaying = true
                return
            }
            writePlaybackReport("PASS: 180-second observation with at least 175 seconds of real playback; \(player.playbackDiagnosticSummary)")
            showNowPlaying = true
            return
        }
        writePlaybackReport("FAIL: no permitted stream started; \(player.playbackDiagnosticSummary)")
    }

    /// Explicit developer check inside the standalone app, without a UI test runner.
    /// It reads the existing account, searches public music and plays a permitted track.
    /// The report contains only results and counts, never an account identifier or media URL.
    func verifyRealPlayback() async {
        guard isAuthenticated else { writePlaybackReport("FAIL: account not restored"); return }
        writePlaybackReport("CHECKING: restored account; playlists=\(playlists.count)")
        selectedSection = .search; selectedPlaylist = nil; searchQuery = "莫扎特"
        await search()
        let candidates = Array(searchResults.filter { !$0.requiresVIP }.prefix(3))
        guard !candidates.isEmpty else { writePlaybackReport("FAIL: no standard tracks returned by live search"); return }
        for track in candidates {
            await play(track, context: searchResults)
            let deadline = Date().addingTimeInterval(40)
            while Date() < deadline, !Task.isCancelled {
                if player.isPlaying, player.currentTrack?.id == track.id, isAuthenticated {
                    let startingPosition = player.position
                    try? await Task.sleep(for: .seconds(3))
                    if player.isPlaying, player.currentTrack?.id == track.id, isAuthenticated,
                       player.position > startingPosition + 1 {
                        writePlaybackReport("PASS: real QQ audio playing with advancing time; playlists=\(playlists.count); search=\(searchResults.count)")
                        player.togglePlayback()
                        showNowPlaying = true
                        return
                    }
                }
                if player.errorMessage != nil { break }
                try? await Task.sleep(for: .milliseconds(300))
            }
            if Task.isCancelled { return }
        }
        writePlaybackReport("FAIL: no permitted stream reached stable playback")
        showNowPlaying = true
    }
    private func writePlaybackReport(_ result: String) {
        if let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? Data(result.utf8).write(to: folder.appendingPathComponent("runtime-playback-check.txt"), options: .atomic)
        }
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
extension AppStore {
    func checkDemoWidgetIntents() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing-demo"), isDemo, let first = DemoCatalog.tracks.first else { return }
        let report = URL.documentsDirectory.appending(path: "widget-intents-check.txt")
        func write(_ text: String) { try? text.write(to: report, atomically: true, encoding: .utf8) }
        func require(_ condition: Bool, _ issue: String) throws {
            if !condition { throw MusicError.message(issue) }
        }
        func waitUntilPlaying() async throws {
            let deadline = ContinuousClock.now.advanced(by: .seconds(10))
            while !player.isPlaying, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
            try require(player.isPlaying, "playback did not start")
        }
        func send(_ action: WidgetTransportAction) async throws {
            _ = try await WidgetTransportIntent(action, testing: WidgetTransport(store: self)).perform()
        }
        write("Running widget controls")
        do {
            await play(first, context: DemoCatalog.tracks)
            try await waitUntilPlaying()
            try await send(.pause)
            guard let initial = WidgetPlaybackSnapshot.read() else { throw MusicError.message("missing snapshot") }
            try require(!initial.isPlaying && initial.title == first.title, "pause did not reach snapshot")
            try await send(.forward)
            guard let advanced = WidgetPlaybackSnapshot.read(),
                  let index = advanced.lyricIndex(at: .now) else { throw MusicError.message("missing timed lyric") }
            try require(abs(advanced.position - initial.position - 15) < 0.6, "forward seek failed")
            try require(advanced.lyrics?[index].text == DemoCatalog.lyrics[index].text && index > 0, "wrong lyric after seek")
            try await send(.rewind)
            try require(abs(player.position - initial.position) < 0.6, "rewind failed")
            // The demo startup adapter restores a paused bookmark with no AVPlayerItem.
            await start()
            try require(!player.isPlaying && player.currentTrack?.id == first.id, "bookmark restore failed")
            try await send(.play)
            try await waitUntilPlaying()
            try await send(.next)
            try require(player.currentTrack?.id == DemoCatalog.tracks[1].id, "next failed")
            try await send(.previous)
            try require(player.currentTrack?.id == first.id, "previous failed")
            try await send(.pause)
            try require(WidgetPlaybackSnapshot.read()?.isPlaying == false, "paused widget clock still advancing")
            write("PASS: native AppIntent play/pause/next/previous/forward/rewind, shared playback state and timed lyrics")
        } catch { write("FAIL: \(error.localizedDescription)") }
    }
}
#endif
