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
    fileprivate static var homeHook: (() async throws -> HomeResponse)?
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
    func playlists() async throws -> PlaylistsResponse { PlaylistsResponse(playlists: []) }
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
    func stream(track: Track, quality: AudioQuality = .standard) async throws -> StreamResponse {
        StreamResponse(url: URL(string: "https://qq.com/offline-fixture")!, quality: "Offline fixture")
    }
    func lyrics(track: Track) async throws -> LyricsResponse { LyricsResponse(lines: []) }
}

@MainActor final class PlayerController {
    var onSelect: ((Track) -> Void)?
    var lyrics: [LyricLine] = []
    var currentTrack: Track?
    func stop() { currentTrack = nil }
    func prepare(_ track: Track, context: [Track]) { currentTrack = track }
    func load(url: URL) throws {}
    func load(urls: [URL]) throws {}
    func load(stream: StreamResponse) throws {}
    func replaceStream(_ stream: StreamResponse) throws {}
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
    }

    @MainActor static func main() async {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-demo") {
            resetFixtures()
            CredentialVault.saved = Data("preserved-account".utf8)
            let store = AppStore()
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
        let first = AppStore()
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
        let second = AppStore()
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
        let third = AppStore()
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
        let fourth = AppStore()
        let pendingSMS = Task { await fourth.requestSMS(phone: phone, countryCode: "86") }
        await ready(oldSMS)
        fourth.phoneInputChanged()
        oldSMS.succeed(SMSChallenge(status: "captcha", captchaURL: URL(string: "https://y.qq.com/security")))
        let oldSMSResult = await pendingSMS.value
        precondition(!oldSMSResult && fourth.captchaURL == nil && fourth.authMessage == nil && !fourth.isAuthenticating)
        print("PASS 5/6: changed phone discards a stale CAPTCHA response")
    }
}
