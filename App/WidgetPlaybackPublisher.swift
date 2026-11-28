import Foundation
import SwiftUI
import WidgetKit

private enum WidgetRefresh: Int, Comparable {
    case lyrics, playback, all

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    func send() {
        let lyrics = ["SoundIsleLyrics", "SoundIsleLyricSpotlight", "SoundIsleLyricPage"]
        switch self {
        case .all:
            WidgetCenter.shared.reloadAllTimelines()
        case .playback:
            for kind in lyrics + ["SoundIsleRecord", "SoundIsleListeningPosition", "SoundIsleCassette", "SoundIslePractice"] {
                WidgetCenter.shared.reloadTimelines(ofKind: kind)
            }
        case .lyrics:
            for kind in lyrics { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        }
    }
}

@MainActor
final class WidgetPlaybackPublisher {
    private let artwork = WidgetArtworkPublisher()
    private var lastTrackID: String?
    private var lastLyricsRevision: UInt64?
    private var lastSnapshot: WidgetPlaybackSnapshot?
    private var pendingRefresh: WidgetRefresh?
    private var lastRefresh: ContinuousClock.Instant?
    private var scheduledRefresh: Task<Void, Never>?

    func update(track: Track, position: Double, duration: Double, isPlaying: Bool, wantsPlayback: Bool,
                lyrics: [LyricLine], lyricsRevision: UInt64, clockChanged: Bool = false) {
        let now = Date.now
        let duration = duration.isFinite ? max(0, duration) : 0
        let position = position.isFinite ? max(0, min(position, duration > 0 ? duration : position)) : 0
        let artworkKey = artwork.update(url: track.artworkURL)
        let previous = lastSnapshot
        let metadataChanged = lastTrackID != track.id || previous?.title != track.title || previous?.artist != track.artist
            || previous?.album != track.album || previous?.artworkKey != artworkKey
        let lyricsChanged = lastTrackID != track.id || lastLyricsRevision != lyricsRevision
        var refresh: WidgetRefresh?
        if metadataChanged {
            refresh = .all
        } else if let previous {
            let drift = abs(previous.elapsed(at: now) - position)
            // User seeks may move just across a lyric boundary. Ordinary media
            // ticks can jitter and only need to correct a materially drifting clock.
            let clockTolerance = clockChanged || !isPlaying ? 0.001 : 0.30
            if isPlaying != previous.isPlaying || wantsPlayback != previous.wantsPlayback
                || abs(duration - previous.duration) >= 0.05 || drift >= clockTolerance {
                refresh = .playback
            } else if lyricsChanged {
                refresh = .lyrics
            } else if !isPlaying || now.timeIntervalSince(previous.updatedAt) < 15 {
                return
            }
        }

        let displayedLyrics: [WidgetLyricLine]?
        if lyricsChanged {
            displayedLyrics = lyrics.compactMap { line in
                guard line.time.isFinite, line.time >= 0, !line.text.isEmpty else { return nil }
                return WidgetLyricLine(time: line.time, text: line.text)
            }
        } else {
            displayedLyrics = previous?.lyrics
        }
        let snapshot = WidgetPlaybackSnapshot(title: track.title, artist: track.artist, position: position, duration: duration,
                                              isPlaying: isPlaying, updatedAt: now, lyrics: displayedLyrics,
                                              album: track.album, artworkKey: artworkKey, wantsPlayback: wantsPlayback)
        guard snapshot.save() else { return }
        lastTrackID = track.id
        lastLyricsRevision = lyricsRevision
        lastSnapshot = snapshot
        if let refresh { request(refresh) }
    }

    // The intent completion can read the new snapshot immediately. Coalesce only
    // WidgetCenter requests when selection, lyrics, and player readiness arrive together.
    private func request(_ refresh: WidgetRefresh) {
        pendingRefresh = max(pendingRefresh ?? refresh, refresh)
        if let lastRefresh, ContinuousClock.now < lastRefresh + .milliseconds(120) {
            guard scheduledRefresh == nil else { return }
            scheduledRefresh = Task { [weak self] in
                try? await Task.sleep(until: lastRefresh + .milliseconds(120), clock: .continuous)
                self?.flushRefresh()
            }
        } else {
            flushRefresh()
        }
    }

    private func flushRefresh() {
        scheduledRefresh = nil
        guard let refresh = pendingRefresh else { return }
        pendingRefresh = nil
        lastRefresh = .now
        refresh.send()
    }

    func clear() {
        artwork.clear()
        let removed = WidgetPlaybackSnapshot.clear()
        let hadSnapshot = lastSnapshot != nil
        lastTrackID = nil
        lastLyricsRevision = nil
        lastSnapshot = nil
        if removed || hadSnapshot { request(.all) }
    }
}

struct WidgetLyricColorSync: ViewModifier {
    @Environment(\.self) private var environment
    private var preferences = LyricColorPreferences()

    func body(content: Content) -> some View {
        let palette = preferences.palette
        let colors = WidgetLyricColors(playing: rgb(palette.playing), inactive: rgb(palette.inactive))
        content.task(id: colors) {
            // Coalesce the intermediate values produced by dragging a color picker.
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if colors.saveIfChanged() { WidgetRefresh.lyrics.send() }
        }
    }

    private func rgb(_ color: Color) -> Int {
        let resolved = color.resolve(in: environment)
        func byte(_ value: Float) -> Int { Int((max(0, min(value, 1)) * 255).rounded()) }
        return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
    }
}
