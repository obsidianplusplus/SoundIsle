import Foundation

// This executable is built only by Scripts/test_auth_state.sh. The script compiles
// the actual AppStore.swift, Models.swift and DemoCatalog.swift with these offline
// adapters. No copy of AppStore, network requests, AVPlayer or real Keychain is used.
// It deliberately lives outside both the SwiftPM and visionOS UI test targets.

@MainActor private final class Gate<Value: Sendable> {
    private(set) var continuation: CheckedContinuation<Value, any Error>?

    func wait() async throws -> Value {
        try await withCheckedThrowingContinuation { continuation = $0 }
    }

    func succeed(_ value: Value) {
        continuation?.resume(returning: value)
        continuation = nil
    }

    func failUnauthorized() {
        continuation?.resume(throwing: MusicError.unauthorized)
        continuation = nil
    }
}

struct ProbeCredential { var musicID: String }

@MainActor struct CredentialVault {
    static var saved: Data?
    func read() -> Data? { Self.saved }
    func save(_ data: Data) throws { Self.saved = data }
    func delete() { Self.saved = nil }
}

@MainActor final class QQMusicClient {
    fileprivate static var profileHook: ((QQMusicClient) async throws -> UserProfile)?
    fileprivate static var loginHook: ((QQMusicClient) async throws -> UserProfile)?
    fileprivate static var smsHook: (() async throws -> SMSChallenge)?
    fileprivate static var playlistsHook: ((Int) async throws -> PlaylistsResponse)?
    fileprivate static var homeHook: (() async throws -> HomeResponse)?
    fileprivate static var streamHook: ((AudioQuality) async throws -> StreamResponse)?
    fileprivate static var streamRequests = 0
    fileprivate static var spatialRequests = 0
    private(set) var credential: ProbeCredential?

    init(credentialData: Data? = nil) {
        if let credentialData {
            credential = ProbeCredential(musicID: String(decoding: credentialData, as: UTF8.self))
        }
    }

    func exportCredential() -> Data? { credential.map { Data($0.musicID.utf8) } }

    func profile() async throws -> UserProfile {
        if let hook = Self.profileHook { return try await hook(self) }
        let identifier = credential?.musicID ?? "none"
        return UserProfile(id: identifier, nickname: identifier)
    }

    func login(phone: String, code: String, countryCode: String) async throws -> UserProfile {
        guard let hook = Self.loginHook else { preconditionFailure("Missing offline login fixture") }
        let user = try await hook(self)
        credential = ProbeCredential(musicID: user.id)
        return user
    }

    func sendSMS(phone: String, countryCode: String) async throws -> SMSChallenge {
        guard let hook = Self.smsHook else { preconditionFailure("Missing offline SMS fixture") }
        return try await hook()
    }

    func logout() async throws { credential = nil }

    func home() async throws -> HomeResponse {
        if let hook = Self.homeHook { return try await hook() }
        return HomeResponse(playlists: [], tracks: [])
    }

    // Empty catalog adapters satisfy AppStore's other paths without external work.
    func playlists(page: Int = 1) async throws -> PlaylistsResponse {
        if let hook = Self.playlistsHook { return try await hook(page) }
        return PlaylistsResponse(playlists: [])
    }
    func likes(page: Int) async throws -> TracksResponse { TracksResponse(tracks: []) }
    func playlist(id: String, page: Int) async throws -> PlaylistResponse {
        PlaylistResponse(playlist: MusicPlaylist(id: id, title: "Offline fixture"), tracks: [])
    }
    func search(query: String, page: Int) async throws -> SearchResponse { SearchResponse(tracks: [], hasMore: false) }
    func createPlaylist(title: String) async throws -> MusicPlaylist { MusicPlaylist(id: "fixture", title: title) }
    func deletePlaylist(_ playlist: MusicPlaylist) async throws {}
    func addToPlaylist(track: Track, playlist: MusicPlaylist) async throws {}
    func removeFromPlaylist(track: Track, playlist: MusicPlaylist) async throws {}
    func setLike(track: Track, liked: Bool) async throws {}
    func playableSpatialSource(for quality: AudioQuality, urls: [URL]) async -> URL? {
        Self.spatialRequests += 1
        return urls.first
    }
    func stream(track: Track, quality: AudioQuality = .standard) async throws -> StreamResponse {
        Self.streamRequests += 1
        if let hook = Self.streamHook { return try await hook(quality) }
        return StreamResponse(url: URL(string: "https://qq.com/offline-fixture")!, quality: AudioQuality.standard.title,
                       resolvedQuality: .standard, availableQualities: [.standard, .high])
    }
    func lyrics(track: Track) async throws -> LyricsResponse { LyricsResponse(lines: []) }
}

@MainActor final class WidgetPlaybackPublisher {
    func update(track: Track, position: Double, duration: Double, isPlaying: Bool, wantsPlayback: Bool,
                lyrics: [LyricLine], lyricsRevision: UInt64, clockChanged: Bool = false) {}
    func clear() {}
}

@MainActor final class PlayerController {
    var onPlaybackChanged: ((Bool) -> Void)?
    var onReload: ((Track) -> Task<Void, Never>?)?
    var position = 0.0
    var lyricPlaybackPosition: Double { position }
    var duration = 0.0
    var queue: [Track] = []
    var isPlaying = false
    var wantsPlayback: Bool { isPlaying }
    var onSelect: ((Track) -> Task<Void, Never>?)?
    var lyricsRevision: UInt64 = 0
    var lyrics: [LyricLine] = []
    var currentTrack: Track?
    func stop() { currentTrack = nil }
    func prepare(_ track: Track, context: [Track], bookmark: PlaybackBookmark? = nil) {
        currentTrack = track; queue = context; position = bookmark?.position ?? 0; duration = track.duration
    }
    func load(url: URL) throws {}
    func load(urls: [URL]) throws {}
    var actualQuality: AudioQuality?
    private(set) var replacements = 0
    func load(stream: StreamResponse) throws { actualQuality = stream.resolvedQuality }
    func replaceStream(_ stream: StreamResponse) throws {
        replacements += 1
        actualQuality = stream.resolvedQuality
    }
    func fail(_ message: String) {}
}

@main private struct AuthStateProbe {
    // These placeholders are consumed only by the offline adapter above.
    private static let phone = String(repeating: "0", count: 11)
    private static let code = String(repeating: "0", count: 6)

    @MainActor private static func ready<Value: Sendable>(_ gate: Gate<Value>) async {
        let deadline = Date().addingTimeInterval(5)
        while gate.continuation == nil {
            precondition(Date() < deadline, "Expected authentication suspension was not reached")
            await Task.yield()
        }
    }

    @MainActor private static func resetFixtures() {
        CredentialVault.saved = nil
        QQMusicClient.profileHook = nil
        QQMusicClient.loginHook = nil
        QQMusicClient.smsHook = nil
        QQMusicClient.homeHook = nil
        QQMusicClient.playlistsHook = nil
        QQMusicClient.streamHook = nil
        QQMusicClient.streamRequests = 0
        QQMusicClient.spatialRequests = 0
    }

    @MainActor private static func checkCatalogPaging(bookmarks: PlaybackBookmarkFiles) async {
        resetFixtures()
        CredentialVault.saved = Data("library-listener".utf8)
        let first = MusicPlaylist(id: "first", title: "First")
        let second = MusicPlaylist(id: "second", title: "Second")
        let gate = Gate<PlaylistsResponse>()
        var requested: [Int] = []
        QQMusicClient.playlistsHook = { page in
            requested.append(page)
            switch page {
            case 1: return PlaylistsResponse(playlists: [first], nextPage: 2)
            case 2: return try await gate.wait()
            default:
                if requested.filter({ $0 == 3 }).count == 1 { throw URLError(.networkConnectionLost) }
                return PlaylistsResponse(playlists: [second], nextPage: page + 1)
            }
        }
        let store = AppStore(bookmarks: bookmarks)
        await store.start()
        precondition(requested == [1])
        let pageTwo = store.libraryPaging.automaticPage!
        let fetch = Task { await store.loadLibraryPage(pageTwo) }
        await ready(gate)
        await store.loadLibraryPage(pageTwo)
        precondition(requested == [1, 2])
        gate.succeed(PlaylistsResponse(playlists: [first, second, second], nextPage: 3))
        await fetch.value
        precondition(store.playlists.map(\.id) == [first.id, second.id])
        let pageThree = store.libraryPaging.automaticPage!
        await store.loadLibraryPage(pageThree)
        precondition(store.libraryPaging.failed && store.libraryPaging.automaticPage == nil)
        await store.loadLibraryPage(pageThree)
        precondition(requested == [1, 2, 3])
        await store.loadLibraryPage(store.libraryPaging.pending!)
        precondition(store.libraryPaging.automaticPage?.number == 4)
        await store.loadLibraryPage(store.libraryPaging.automaticPage!)
        precondition(requested == [1, 2, 3, 3, 4] && store.libraryPaging.pending == nil)
        print("PASS: on-demand library paging, coalescing, duplicate pages and retry")
    }

    @MainActor static func main() async {
        let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let bookmarks = PlaybackBookmarkFiles(directory: scratch)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-demo") {
            resetFixtures()
            CredentialVault.saved = Data("preserved-account".utf8)
            let store = AppStore(bookmarks: bookmarks)
            await store.start()
            precondition(store.isDemo && !store.isAuthenticated)
            precondition(CredentialVault.saved == Data("preserved-account".utf8))
            print("PASS 6/6: UI demo mode preserves the saved credential")
            return
        }

        // Release the old restore only after the new account is committed.
        resetFixtures()
        CredentialVault.saved = Data("old-account".utf8)
        let restoration = Gate<UserProfile>()
        let home = Gate<HomeResponse>()
        QQMusicClient.profileHook = { _ in try await restoration.wait() }
        QQMusicClient.loginHook = { _ in UserProfile(id: "new-account", nickname: "new-account") }
        QQMusicClient.homeHook = { try await home.wait() }
        let first = AppStore(bookmarks: bookmarks)
        let restoreTask = Task { await first.start() }
        await ready(restoration)
        let loginTask = Task { await first.login(phone: phone, code: code, countryCode: "86") }
        await ready(home)
        precondition(first.isAuthenticated && !first.isAuthenticating)
        print("PASS 1/6: authentication busy ends when the account commits")
        restoration.failUnauthorized()
        await restoreTask.value
        precondition(first.nickname == "new-account" && first.errorMessage == nil)
        home.succeed(HomeResponse(playlists: [], tracks: []))
        let loggedIn = await loginTask.value
        precondition(loggedIn && first.isAuthenticated)
        print("PASS 2/6: stale restoration cannot replace a new login")

        // Cancel a login, begin another operation, then release the cancelled task.
        resetFixtures()
        let cancelledLogin = Gate<UserProfile>()
        let currentSMS = Gate<SMSChallenge>()
        QQMusicClient.loginHook = { _ in try await cancelledLogin.wait() }
        QQMusicClient.smsHook = { try await currentSMS.wait() }
        let second = AppStore(bookmarks: bookmarks)
        let oldTask = Task { await second.login(phone: phone, code: code, countryCode: "86") }
        await ready(cancelledLogin)
        second.enterDemo()
        let smsTask = Task { await second.requestSMS(phone: phone, countryCode: "86") }
        await ready(currentSMS)
        cancelledLogin.succeed(UserProfile(id: "cancelled-account", nickname: "cancelled-account"))
        let obsoleteResult = await oldTask.value
        precondition(!obsoleteResult && second.isDemo && !second.isAuthenticated && second.isAuthenticating)
        precondition(CredentialVault.saved == nil)
        currentSMS.succeed(SMSChallenge(status: "sent", retryAfter: 60))
        let sent = await smsTask.value
        precondition(sent && !second.isAuthenticating)
        print("PASS 3/6: demo cancels pending login; its stale defer cannot clear newer auth busy state")

        // An account is visible while its catalog is pending; logout must work now.
        resetFixtures()
        let obsoleteHome = Gate<HomeResponse>()
        QQMusicClient.loginHook = { _ in UserProfile(id: "account", nickname: "account") }
        QQMusicClient.homeHook = { try await obsoleteHome.wait() }
        let third = AppStore(bookmarks: bookmarks)
        let loadingLogin = Task { await third.login(phone: phone, code: code, countryCode: "86") }
        await ready(obsoleteHome)
        await third.logout()
        precondition(third.isDemo && !third.isAuthenticated && CredentialVault.saved == nil)
        obsoleteHome.failUnauthorized()
        let obsoleteLogin = await loadingLogin.value
        precondition(!obsoleteLogin && third.errorMessage == nil && !third.showLogin)
        print("PASS 4/6: logout clears locally; stale catalog failure cannot reopen login")

        // Changing the input invalidates an old challenge even if it completes later.
        resetFixtures()
        let oldSMS = Gate<SMSChallenge>()
        QQMusicClient.smsHook = { try await oldSMS.wait() }
        let fourth = AppStore(bookmarks: bookmarks)
        let pendingSMS = Task { await fourth.requestSMS(phone: phone, countryCode: "86") }
        await ready(oldSMS)
        fourth.phoneInputChanged()
        oldSMS.succeed(SMSChallenge(status: "captcha", captchaURL: URL(string: "https://y.qq.com/security")))
        let oldSMSResult = await pendingSMS.value
        precondition(!oldSMSResult && fourth.captchaURL == nil && fourth.authMessage == nil && !fourth.isAuthenticating)
        print("PASS 5/6: changed phone discards a stale CAPTCHA response")

        // An offline cold launch can display the saved track before the profile
        // service responds. Changing accounts cannot adopt a previous bookmark.
        resetFixtures()
        let owner = PlaybackBookmarkFiles.account("saved-listener")
        let track = Track(id: "song", title: "Saved song", artist: "Artist", album: "Album", duration: 180)
        let bookmark = PlaybackBookmark(owner: owner, track: track, queue: [track], position: 72, duration: 180)
        try! bookmarks.write(bookmark)
        precondition(bookmarks.read(owner: PlaybackBookmarkFiles.account("another-listener")) == nil)
        CredentialVault.saved = Data("saved-listener".utf8)
        QQMusicClient.profileHook = { _ in throw URLError(.notConnectedToInternet) }
        let offline = AppStore(bookmarks: bookmarks)
        precondition(offline.player.currentTrack?.id == track.id && offline.player.position == 72)
        precondition(!offline.player.isPlaying && !offline.isLocalPlayback)
        await offline.start()
        let qualityDeadline = Date().addingTimeInterval(5)
        while offline.isLookingUpQualities {
            precondition(Date() < qualityDeadline)
            await Task.yield()
        }
        precondition(offline.qualityChoices == [.standard, .high])
        let originalPreference = UserDefaults.standard.object(forKey: "playback.audioQuality")
        offline.setPreferredAudioQuality(.master)
        await offline.changeAudioQuality(to: .high)
        precondition(offline.preferredAudioQuality == .master && UserDefaults.standard.string(forKey: "playback.audioQuality") == AudioQuality.master.rawValue)
        offline.setPreferredAudioQuality(.lowAAC)
        precondition(offline.selectedAudioQuality == .high && offline.player.actualQuality == nil)
        UserDefaults.standard.set(originalPreference, forKey: "playback.audioQuality")
        precondition(offline.player.currentTrack?.id == track.id && offline.player.position == 72)
        offline.player.actualQuality = .standard
        let before = QQMusicClient.streamRequests
        for playing in [false, true] {
            offline.player.isPlaying = playing
            await offline.changeAudioQuality(to: .standard)
            precondition(offline.player.position == 72 && offline.player.isPlaying == playing)
            precondition(offline.player.replacements == 0 && QQMusicClient.streamRequests == before)
        }
        // The service can return the current audio when a requested tier falls back.
        await offline.changeAudioQuality(to: .high)
        precondition(offline.player.replacements == 0 && QQMusicClient.streamRequests == before + 1)
        let pending = Gate<StreamResponse>()
        QQMusicClient.streamHook = { _ in try await pending.wait() }
        let switching = Task { await offline.changeAudioQuality(to: .high) }
        await ready(pending)
        await offline.changeAudioQuality(to: .high)
        precondition(QQMusicClient.streamRequests == before + 2)
        await offline.changeAudioQuality(to: .standard)
        let high = StreamResponse(url: URL(string: "https://qq.com/offline-fixture")!, quality: AudioQuality.high.title,
                                  resolvedQuality: .high, availableQualities: [.standard, .high])
        pending.succeed(high)
        await switching.value
        precondition(offline.player.replacements == 0 && !offline.isChangingAudioQuality)
        QQMusicClient.streamHook = { _ in high }
        await offline.changeAudioQuality(to: .high)
        precondition(offline.player.replacements == 1 && offline.player.actualQuality == .high)
        print("PASS: selecting active quality, duplicate and superseded requests, and fallback retain the active item")
        await offline.logout()
        precondition(bookmarks.read(owner: owner) == nil && offline.player.currentTrack == nil)
        print("PASS: offline playback restore, account isolation and logout cleanup")
        await checkCatalogPaging(bookmarks: bookmarks)
        await checkSpatialInspection(bookmarks: bookmarks)
    }

    @MainActor private static func checkSpatialInspection(bookmarks: PlaybackBookmarkFiles) async {
        resetFixtures()
        CredentialVault.saved = Data("spatial-listener".utf8)
        let store = AppStore(bookmarks: bookmarks)
        let track = Track(id: "spatial-song", title: "Song", artist: "Artist", album: "Album", duration: 180)
        let url = URL(string: "https://qq.com/offline-fixture")!
        QQMusicClient.streamHook = { _ in
            StreamResponse(url: url, quality: "Example", resolvedQuality: .standard, availableQualities: [.standard],
                           sourcesToInspect: [.dolbyAtmos: [url]])
        }
        for startsPlaying in [true, false] {
            store.player.isPlaying = false
            let requests = QQMusicClient.spatialRequests
            await store.play(track)
            precondition(store.canInspectSpatialQualities && QQMusicClient.spatialRequests == requests)
            precondition(store.qualityChoices == [.standard])
            if startsPlaying {
                store.player.isPlaying = true
                store.player.onPlaybackChanged?(true)
            } else {
                store.inspectSpatialQualities()
            }
            let deadline = ContinuousClock.now + .seconds(3)
            while !store.qualityChoices.contains(.dolbyAtmos) {
                precondition(ContinuousClock.now < deadline)
                await Task.yield()
            }
            precondition(QQMusicClient.spatialRequests == requests + 1 && !store.canInspectSpatialQualities)
        }
        print("PASS: spatial formats are checked after playback starts or on an explicit request")
    }
}
