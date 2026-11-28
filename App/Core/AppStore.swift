import Foundation
import Observation

@MainActor @Observable
final class AppStore {
    var selectedSection: AppSection = .discover
    private(set) var isDemo = true
    private(set) var profile: UserProfile?
    var likesHasMore = false
    private var likesNextPage = 1
    var playlists: [MusicPlaylist] = []
    var featuredPlaylists: [MusicPlaylist] = []
    var recommendedTracks: [Track] = []
    var likedTracks: [Track] = []
    var recentTracks: [Track] = []
    var searchResults: [Track] = []
    var searchQuery = ""
    var searchHasMore = false
    var isLoading = false
    var isSearching = false
    var errorMessage: String?
    var toastMessage: String?
    var showLogin = false
    var showSettings = false
    var showQueue = false
    var showNowPlaying = false
    var theme: AppTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "appearance.theme") ?? "") ?? .mint {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "appearance.theme") }
    }
    private(set) var preferredAudioQuality: AudioQuality = AudioQuality(rawValue: UserDefaults.standard.string(forKey: "playback.audioQuality") ?? "") ?? .standard
    private(set) var availableAudioQualities: [AudioQuality] = []
    private(set) var isChangingAudioQuality = false
    private(set) var isResolvingPlayback = false
    private var restoredQualityLookup: Task<Void, Never>?
    var isLookingUpQualities: Bool { isResolvingPlayback || restoredQualityLookup != nil }
    private(set) var isLoadingLyrics = false
    var selectedPlaylist: MusicPlaylist?
    var playlistTracks: [Track] = []
    var isPlaylistLoading = false
    var playlistHasMore = false
    private var playlistNextPage = 1
    private var demoPlaylistTracks: [String: [Track]] = [:]
    var authMessage: String?
    var isAuthenticating = false
    var smsRetryDate: Date?
    var captchaURL: URL?
    let player = PlayerController()
    @ObservationIgnored private var api: QQMusicClient
    @ObservationIgnored private let vault = CredentialVault()
    @ObservationIgnored private let bookmarks: PlaybackBookmarkFiles
    @ObservationIgnored private let widgetPublisher = WidgetPlaybackPublisher()
    @ObservationIgnored private var playbackOwner: String?
    @ObservationIgnored private var lastBookmarkWrite: ContinuousClock.Instant?
    @ObservationIgnored private var playbackRequest = UUID()
    @ObservationIgnored private var audioQualityRequest = UUID()
    @ObservationIgnored private var spatialInspection: Task<Void, Never>?
    @ObservationIgnored private var searchRequest = UUID()
    @ObservationIgnored private var playlistRequest = UUID()
    @ObservationIgnored private var homeRequest = UUID()
    @ObservationIgnored private var sessionRevision = UUID()
    @ObservationIgnored private var authRequest: UUID?
    @ObservationIgnored private var restorationRequest: UUID?
    @ObservationIgnored private var pendingLikes: Set<String> = []
    @ObservationIgnored private var searchPage = 1
    @ObservationIgnored private var lastSearch = ""
    var isAuthenticated: Bool { profile != nil && !isDemo }
    var hasPendingAccount: Bool { api.credential != nil && profile == nil }
    var nickname: String { profile?.nickname ?? "音乐漫游者" }
    var allPlaylistCount: Int { playlists.count }

    init(bookmarks: PlaybackBookmarkFiles = PlaybackBookmarkFiles()) {
        self.bookmarks = bookmarks
        api = QQMusicClient(credentialData: vault.read())
        configureDemo()
        player.onSelect = { [weak self] track in
            guard let self else { return }
            let request = playbackRequest
            let revision = sessionRevision
            Task { @MainActor [weak self] in
                guard let self, request == self.playbackRequest, revision == self.sessionRevision else { return }
                await self.play(track)
            }
        }
        player.onPlaybackChanged = { [weak self] immediate in self?.savePlayback(immediately: immediate) }
        player.onReload = { [weak self] track in
            guard let self else { return }
            let request = self.playbackRequest
            Task { @MainActor [weak self] in
                guard let self, request == self.playbackRequest, self.player.currentTrack?.id == track.id else { return }
                await self.resolvePlayback(track)
            }
        }
        let owner = api.credential.map { PlaybackBookmarkFiles.account($0.musicID) } ?? PlaybackBookmarkFiles.guest
        if !ProcessInfo.processInfo.arguments.contains("--ui-testing-demo") { restorePlayback(owner: owner) }
    }
    func start() async {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--verify-keychain") {
            let report: String
            do { try CredentialVault.verifyTestRecord(); report = "PASS: signed-app keychain create/read/update/delete" }
            catch { report = "FAIL: \(error.localizedDescription)" }
            if let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                try? Data(report.utf8).write(to: folder.appendingPathComponent("keychain-verification.txt"), options: .atomic)
            }
            return
        }
#endif
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-demo") {
            resetToDemo(preserveVault: true)
            return
        }
        guard api.credential != nil, !isAuthenticated, !isAuthenticating else { return }
        let revision = sessionRevision
        let client = api
        let requestID = UUID()
        restorationRequest = requestID
        do {
            let user = try await client.profile()
            guard restorationRequest == requestID, revision == sessionRevision, api === client else { return }
            restorationRequest = nil
            let owner = PlaybackBookmarkFiles.account(user.id)
            if playbackOwner != owner {
                invalidateAccountRequests()
                detachPlayback()
                restorePlayback(owner: owner)
            }
            let committedRevision = sessionRevision
            profile = user; isDemo = false; clearCatalog(); restoreHistory()
            await loadHome()
            guard committedRevision == sessionRevision, api === client else { return }
            await refreshLibrary()
        } catch {
            guard restorationRequest == requestID, revision == sessionRevision, api === client else { return }
            restorationRequest = nil
            if case MusicError.unauthorized = error {
                invalidateAccountRequests()
                if let id = client.credential?.musicID {
                    detachPlayback()
                    bookmarks.remove(owner: PlaybackBookmarkFiles.account(id))
                }
                api = QQMusicClient(); vault.delete()
                restorePlayback(owner: PlaybackBookmarkFiles.guest)
            }
            errorMessage = "未能恢复登录：\(error.localizedDescription)"
        }
    }
    private func clearCatalog() {
        playlists = []; featuredPlaylists = []; recommendedTracks = []; likedTracks = []
        recentTracks = []; searchResults = []; selectedPlaylist = nil; playlistTracks = []
        searchQuery = ""; searchHasMore = false; lastSearch = ""
        likesHasMore = false; playlistHasMore = false; isPlaylistLoading = false; isSearching = false
    }
    private func configureDemo() {
        featuredPlaylists = DemoCatalog.playlists
        recommendedTracks = DemoCatalog.tracks
        playlists = loadPlaylists()
        if let data = UserDefaults.standard.data(forKey: "demoPlaylistTracks"),
           let items = try? JSONDecoder().decode([String: [Track]].self, from: data) { demoPlaylistTracks = items }
        if demoPlaylistTracks["demo-personal"] == nil { demoPlaylistTracks["demo-personal"] = DemoCatalog.tracks }
        likedTracks = loadTracks(key: "demoLikes")
        recentTracks = loadTracks(key: "demoRecent")
    }
    func enterDemo() {
        if isAuthenticated { return }
        resetToDemo(preserveVault: false)
    }
    private func resetToDemo(preserveVault: Bool) {
        invalidateAccountRequests()
        invalidateAuthentication()
        // QQDeviceIdentity persists its generated protocol identity independently.
        // Detaching the client prevents a cancelled login from installing credentials.
        let previousID = api.credential?.musicID
        detachPlayback()
        api = QQMusicClient()
        if !preserveVault {
            vault.delete()
            if let previousID { bookmarks.remove(owner: PlaybackBookmarkFiles.account(previousID)) }
        }
        profile = nil; isDemo = true
        restorePlayback(owner: PlaybackBookmarkFiles.guest)
        clearCatalog(); configureDemo(); showLogin = false
        authMessage = nil; captchaURL = nil; errorMessage = nil
    }
    private func invalidateAccountRequests() {
        sessionRevision = UUID(); playbackRequest = UUID(); searchRequest = UUID()
        audioQualityRequest = UUID(); availableAudioQualities = []
        spatialInspection?.cancel()
        restoredQualityLookup?.cancel(); restoredQualityLookup = nil
        isChangingAudioQuality = false; isResolvingPlayback = false; isLoadingLyrics = false
        playlistRequest = UUID(); homeRequest = UUID(); pendingLikes.removeAll()
        isLoading = false
    }
    private func invalidateAuthentication() {
        authRequest = nil; restorationRequest = nil; isAuthenticating = false
    }
    private func beginAuthentication() -> UUID {
        let requestID = UUID()
        restorationRequest = nil
        authRequest = requestID; isAuthenticating = true
        return requestID
    }
    private func finishAuthentication(_ requestID: UUID) {
        guard authRequest == requestID else { return }
        authRequest = nil; isAuthenticating = false
    }
    private func isCurrentAuthentication(_ requestID: UUID, revision: UUID, client: QQMusicClient) -> Bool {
        authRequest == requestID && revision == sessionRevision && api === client
    }
    func clearPhoneChallenge() {
        authMessage = nil; captchaURL = nil
    }
    func phoneInputChanged() {
        clearPhoneChallenge()
        // Typing is a new login intent; an older startup restoration cannot win it.
        restorationRequest = nil
        if isAuthenticating {
            let savedCredential = isAuthenticated ? api.exportCredential() : vault.read()
            invalidateAccountRequests(); invalidateAuthentication()
            api = QQMusicClient(credentialData: savedCredential)
        }
    }
    func requestSMS(phone: String, countryCode: String) async -> Bool {
        guard !isAuthenticating else { return false }
        if let retry = smsRetryDate, retry > .now { return false }
        guard validPhone(phone, countryCode: countryCode) else { authMessage = "请输入有效的手机号与国家 / 地区码。"; return false }
        let revision = sessionRevision
        let client = api
        let requestID = beginAuthentication()
        authMessage = nil; captchaURL = nil
        defer { finishAuthentication(requestID) }
        do {
            let response = try await client.sendSMS(phone: phone, countryCode: countryCode)
            guard isCurrentAuthentication(requestID, revision: revision, client: client) else { return false }
            switch response.status {
            case "sent":
                smsRetryDate = .now.addingTimeInterval(Double(response.retryAfter ?? 60))
                authMessage = "验证码已发送，请查看手机短信。"; return true
            case "captcha":
                captchaURL = response.captchaURL
                authMessage = "QQ 音乐需要安全验证。请完成验证后返回，再次获取验证码。"
            case "rateLimited":
                smsRetryDate = .now.addingTimeInterval(Double(response.retryAfter ?? 60))
                authMessage = "请求较频繁，请稍后再试。"
            default: authMessage = "无法发送验证码，请稍后重试。"
            }
        } catch {
            if isCurrentAuthentication(requestID, revision: revision, client: client) { authMessage = error.localizedDescription }
        }
        return false
    }
    func login(phone: String, code: String, countryCode: String) async -> Bool {
        guard !isAuthenticating else { return false }
        guard validPhone(phone, countryCode: countryCode), (4...8).contains(code.count), code.allSatisfy(\.isNumber) else {
            authMessage = "请填写手机号和短信中的验证码。"; return false
        }
        let revision = sessionRevision
        let client = api
        let requestID = beginAuthentication()
        authMessage = nil
        defer { finishAuthentication(requestID) }
        do {
            let user = try await client.login(phone: phone, code: code, countryCode: countryCode)
            guard isCurrentAuthentication(requestID, revision: revision, client: client) else { return false }
            guard let credentialData = client.exportCredential() else { throw MusicError.message("QQ 音乐未返回有效的登录凭证。") }
            try vault.save(credentialData)
            invalidateAccountRequests()
            let committedRevision = sessionRevision
            detachPlayback()
            profile = user; isDemo = false
            restorePlayback(owner: PlaybackBookmarkFiles.account(user.id))
            clearCatalog(); restoreHistory(); showLogin = false; smsRetryDate = nil; captchaURL = nil
            finishAuthentication(requestID)
            toastMessage = "欢迎回来，\(user.nickname)"
            await loadHome()
            guard committedRevision == sessionRevision, api === client else { return false }
            await refreshLibrary()
            return committedRevision == sessionRevision && api === client
        } catch {
            if isCurrentAuthentication(requestID, revision: revision, client: client) {
                if let data = client.exportCredential() { try? vault.save(data) }
                authMessage = error.localizedDescription
            }
            return false
        }
    }
    func retryAccount() async -> Bool {
        guard hasPendingAccount, !isAuthenticating else { return false }
        let revision = sessionRevision
        let client = api
        let requestID = beginAuthentication()
        authMessage = nil
        defer { finishAuthentication(requestID) }
        do {
            let user = try await client.profile()
            guard isCurrentAuthentication(requestID, revision: revision, client: client) else { return false }
            if let data = client.exportCredential() { try vault.save(data) }
            invalidateAccountRequests()
            let committedRevision = sessionRevision
            detachPlayback()
            profile = user; isDemo = false
            restorePlayback(owner: PlaybackBookmarkFiles.account(user.id))
            clearCatalog(); restoreHistory(); showLogin = false
            smsRetryDate = nil; captchaURL = nil
            finishAuthentication(requestID)
            await loadHome()
            guard committedRevision == sessionRevision, api === client else { return false }
            await refreshLibrary()
            return committedRevision == sessionRevision && api === client
        } catch {
            if isCurrentAuthentication(requestID, revision: revision, client: client) { authMessage = error.localizedDescription }
            return false
        }
    }
    private func validPhone(_ phone: String, countryCode: String) -> Bool {
        (6...15).contains(phone.count) && phone.utf8.allSatisfy { (48...57).contains($0) } &&
        (1...3).contains(countryCode.count) && countryCode.utf8.allSatisfy { (48...57).contains($0) } && Int(countryCode) != 0
    }
    func logout() async {
        let oldClient = api
        invalidateAccountRequests(); invalidateAuthentication()
        detachPlayback()
        if let id = oldClient.credential?.musicID { bookmarks.remove(owner: PlaybackBookmarkFiles.account(id)) }
        api = QQMusicClient(); vault.delete()
        profile = nil; isDemo = true; clearCatalog(); configureDemo()
        restorePlayback(owner: PlaybackBookmarkFiles.guest)
        authMessage = nil; captchaURL = nil; errorMessage = nil
        showLogin = false; showSettings = false; toastMessage = "已退出登录。"
        try? await oldClient.logout()
    }
    func loadHome() async {
        guard !isDemo else { return }
        let revision = sessionRevision
        let client = api
        let requestID = UUID(); homeRequest = requestID
        isLoading = true
        defer { if homeRequest == requestID { isLoading = false } }
        do {
            let home = try await client.home()
            guard revision == sessionRevision, api === client, homeRequest == requestID else { return }
            featuredPlaylists = home.playlists; recommendedTracks = home.tracks
        } catch { if revision == sessionRevision, api === client, homeRequest == requestID { handle(error) } }
    }
    func refreshLibrary() async {
        guard !isDemo else { return }
        let revision = sessionRevision
        let client = api
        do {
            let response = try await client.playlists()
            guard revision == sessionRevision, api === client else { return }
            playlists = response.playlists
            await syncLikes()
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func syncLikes() async {
        guard !isDemo else { return }
        let revision = sessionRevision
        let client = api
        do {
            let response = try await client.likes(page: 1)
            guard revision == sessionRevision, api === client else { return }; likedTracks = response.tracks
            likesHasMore = response.hasMore ?? false; likesNextPage = response.nextPage ?? 2
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func loadMoreLikes() async {
        guard !isDemo, likesHasMore else { return }
        let revision = sessionRevision
        let client = api
        do {
            let response = try await client.likes(page: likesNextPage)
            guard revision == sessionRevision, api === client else { return }
            let existing = Set(likedTracks.map(\.id))
            likedTracks.append(contentsOf: response.tracks.filter { !existing.contains($0.id) })
            likesHasMore = response.hasMore ?? false; likesNextPage = response.nextPage ?? (likesNextPage + 1)
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func openPlaylist(_ playlist: MusicPlaylist) async {
        selectedPlaylist = playlist; playlistTracks = []; isPlaylistLoading = true; playlistHasMore = false; playlistNextPage = 1
        let requestID = UUID(); playlistRequest = requestID
        let revision = sessionRevision
        let client = api
        defer { if playlistRequest == requestID { isPlaylistLoading = false } }
        if isDemo { playlistTracks = demoPlaylistTracks[playlist.id] ?? DemoCatalog.tracks; return }
        do {
            let response = try await client.playlist(id: playlist.id, page: 1)
            guard playlistRequest == requestID, revision == sessionRevision, api === client else { return }
            selectedPlaylist = response.playlist; playlistTracks = response.tracks
            playlistHasMore = response.hasMore ?? false; playlistNextPage = response.nextPage ?? 2
        } catch { if playlistRequest == requestID, revision == sessionRevision, api === client { handle(error) } }
    }
    func search(reset: Bool = true) async {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let requestID = UUID(); searchRequest = requestID
        let revision = sessionRevision
        let client = api
        guard !query.isEmpty else { searchResults = []; searchHasMore = false; isSearching = false; return }
        if reset { searchPage = 1; searchResults = []; lastSearch = query }
        isSearching = true
        defer { if searchRequest == requestID { isSearching = false } }
        if isDemo {
            searchResults = DemoCatalog.tracks.filter { "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(query) }
            searchHasMore = false; return
        }
        do {
            let requestedPage = reset ? 1 : searchPage + 1
            let response = try await client.search(query: query, page: requestedPage)
            guard searchRequest == requestID, revision == sessionRevision, api === client,
                  query == searchQuery.trimmingCharacters(in: .whitespacesAndNewlines), !Task.isCancelled else { return }
            let existingIDs = Set(searchResults.map(\.id))
            searchResults.append(contentsOf: response.tracks.filter { !existingIDs.contains($0.id) })
            searchHasMore = response.hasMore; searchPage = requestedPage
        } catch { if searchRequest == requestID, revision == sessionRevision, api === client { handle(error) } }
    }
    func loadMoreSearch() async {
        guard !isSearching, searchHasMore, lastSearch == searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        await search(reset: false)
    }
    func loadMorePlaylist() async {
        guard !isDemo, playlistHasMore, !isPlaylistLoading, let selected = selectedPlaylist else { return }
        let requestID = playlistRequest
        let revision = sessionRevision
        let client = api
        isPlaylistLoading = true
        defer { if requestID == playlistRequest { isPlaylistLoading = false } }
        do {
            let response = try await client.playlist(id: selected.id, page: playlistNextPage)
            guard requestID == playlistRequest, revision == sessionRevision, api === client else { return }
            let existing = Set(playlistTracks.map(\.id))
            playlistTracks.append(contentsOf: response.tracks.filter { !existing.contains($0.id) })
            playlistHasMore = response.hasMore ?? false; playlistNextPage = response.nextPage ?? (playlistNextPage + 1)
        } catch { if requestID == playlistRequest, revision == sessionRevision, api === client { handle(error) } }
    }
    func createPlaylist(title: String) async -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 40 else { errorMessage = "歌单名称须为 1–40 个字符。"; return false }
        let revision = sessionRevision
        let client = api
        do {
            let playlist: MusicPlaylist
            if isDemo {
                playlist = MusicPlaylist(id: "demo-\(UUID().uuidString)", title: title, curator: "本机体验歌单", palette: "mint", isOwned: true)
                demoPlaylistTracks[playlist.id] = []
            } else { playlist = try await client.createPlaylist(title: title) }
            guard revision == sessionRevision, api === client else { return false }
            playlists.insert(playlist, at: 0); persistDemoPlaylists()
            toastMessage = "歌单已创建"; return true
        } catch { if revision == sessionRevision, api === client { handle(error) }; return false }
    }
    func deletePlaylist(_ playlist: MusicPlaylist) async {
        guard playlist.isOwned else { return }
        let revision = sessionRevision
        let client = api
        do {
            if !isDemo { try await client.deletePlaylist(playlist) }
            guard revision == sessionRevision, api === client else { return }
            playlists.removeAll { $0.id == playlist.id }; demoPlaylistTracks.removeValue(forKey: playlist.id)
            if selectedPlaylist?.id == playlist.id { selectedPlaylist = nil; playlistTracks = [] }
            persistDemoPlaylists(); toastMessage = "歌单已删除"
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func addToPlaylist(track: Track, playlist: MusicPlaylist) async {
        guard playlist.isOwned else { return }
        let revision = sessionRevision
        let client = api
        do {
            if isDemo {
                var tracks = demoPlaylistTracks[playlist.id] ?? []
                guard !tracks.contains(where: { $0.id == track.id }) else { toastMessage = "这首歌已在歌单中"; return }
                tracks.append(track); demoPlaylistTracks[playlist.id] = tracks
            } else { try await client.addToPlaylist(track: track, playlist: playlist) }
            guard revision == sessionRevision, api === client else { return }
            if let index = playlists.firstIndex(where: { $0.id == playlist.id }) { playlists[index].trackCount += 1 }
            if selectedPlaylist?.id == playlist.id, !playlistTracks.contains(where: { $0.id == track.id }) { playlistTracks.append(track) }
            persistDemoPlaylists(); toastMessage = "已加入「\(playlist.title)」"
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func removeFromPlaylist(track: Track, playlist: MusicPlaylist) async {
        guard playlist.isOwned else { return }
        let revision = sessionRevision
        let client = api
        do {
            if isDemo { demoPlaylistTracks[playlist.id]?.removeAll { $0.id == track.id } }
            else { try await client.removeFromPlaylist(track: track, playlist: playlist) }
            guard revision == sessionRevision, api === client else { return }
            if let index = playlists.firstIndex(where: { $0.id == playlist.id }) { playlists[index].trackCount = max(0, playlists[index].trackCount - 1) }
            if selectedPlaylist?.id == playlist.id { playlistTracks.removeAll { $0.id == track.id } }
            persistDemoPlaylists(); toastMessage = "已从歌单移除"
        } catch { if revision == sessionRevision, api === client { handle(error) } }
    }
    func isLiked(_ track: Track) -> Bool { likedTracks.contains { $0.id == track.id } }
    func toggleLike(_ track: Track) {
        let liked = !isLiked(track)
        if isDemo {
            applyLike(track, liked: liked); saveTracks(likedTracks, key: "demoLikes"); return
        }
        guard !pendingLikes.contains(track.id) else { return }
        pendingLikes.insert(track.id)
        let revision = sessionRevision
        let client = api
        Task { @MainActor in
            defer { if revision == sessionRevision { pendingLikes.remove(track.id) } }
            guard revision == sessionRevision, api === client else { return }
            do {
                try await client.setLike(track: track, liked: liked)
                guard revision == sessionRevision, api === client else { return }
                applyLike(track, liked: liked)
            } catch { if revision == sessionRevision, api === client { handle(error) } }
        }
    }
    private func applyLike(_ track: Track, liked: Bool) {
        likedTracks.removeAll { $0.id == track.id }
        if liked { likedTracks.insert(track, at: 0) }
        toastMessage = liked ? "已加入我喜欢" : "已取消喜欢"
    }
    func play(_ track: Track, context: [Track] = []) async {
        let owner = track.demoResource == nil ? api.credential.map { PlaybackBookmarkFiles.account($0.musicID) } : PlaybackBookmarkFiles.guest
        guard let owner else { handle(MusicError.unauthorized); return }
        if playbackOwner != owner { detachPlayback() }
        playbackOwner = owner
        player.prepare(track, context: context)
        await resolvePlayback(track)
    }

    private func resolvePlayback(_ track: Track) async {
        let local = track.demoResource != nil
        let requestID = UUID(); playbackRequest = requestID
        audioQualityRequest = UUID(); availableAudioQualities = []
        spatialInspection?.cancel()
        restoredQualityLookup?.cancel(); restoredQualityLookup = nil
        isChangingAudioQuality = false; isResolvingPlayback = true
        isLoadingLyrics = !local
        defer {
            if playbackRequest == requestID {
                isResolvingPlayback = false
                isLoadingLyrics = false
            }
        }
        let revision = sessionRevision
        let client = api
        do {
            let stream: StreamResponse?
            if local {
                guard let resource = track.demoResource, let local = Bundle.main.url(forResource: resource, withExtension: "wav") else {
                    throw MusicError.message("找不到体验音频，请检查 App 资源是否完整。")
                }
                try player.load(urls: [local])
                stream = nil
            } else {
                // A preference change during resolution applies to this track as well.
                var requestedQuality = preferredAudioQuality
                var resolvedStream = try await client.stream(track: track, quality: requestedQuality)
                guard playbackRequest == requestID, revision == sessionRevision, api === client else { return }
                while requestedQuality != preferredAudioQuality {
                    requestedQuality = preferredAudioQuality
                    resolvedStream = try await client.stream(track: track, quality: requestedQuality)
                    guard playbackRequest == requestID, revision == sessionRevision, api === client else { return }
                }
                stream = resolvedStream
            }
            guard playbackRequest == requestID, revision == sessionRevision, api === client else { return }
            if let stream {
                try player.load(stream: stream)
                showQualities(for: stream, client: client)
                if let notice = stream.qualityNotice { toastMessage = notice }
            }
            isResolvingPlayback = false
            let key = local ? "demoRecent" : "recent-\(client.credential?.musicID ?? "")"
            var recent = key == historyKey ? recentTracks : loadTracks(key: key)
            recent.removeAll { $0.id == track.id }
            recent = [track] + recent.prefix(99)
            saveTracks(recent, key: key)
            if key == historyKey { recentTracks = recent }
            if local { player.lyrics = DemoCatalog.lyrics }
            else {
                // Lyrics failing must not stop otherwise valid audio playback.
                if let response = try? await client.lyrics(track: track), playbackRequest == requestID,
                   revision == sessionRevision, api === client {
                    player.lyrics = response.lines
                }
            }
        } catch {
            guard playbackRequest == requestID, revision == sessionRevision, api === client else { return }
            player.fail(error.localizedDescription); handle(error)
        }
    }
    var isLocalPlayback: Bool { player.currentTrack.map { $0.demoResource != nil } ?? isDemo }

    var qualityChoices: [AudioQuality] {
        if !isLocalPlayback, player.currentTrack != nil { return availableAudioQualities }
        return AudioQuality.allCases.filter { !$0.requiresInspection || $0 == preferredAudioQuality }
    }

    var selectedAudioQuality: AudioQuality? {
        guard !isLocalPlayback, player.currentTrack != nil else { return preferredAudioQuality }
        return player.actualQuality ?? preferredAudioQuality.fallbackOrder.first(where: availableAudioQualities.contains)
            ?? availableAudioQualities.first
    }

    private func showQualities(for stream: StreamResponse, client: QQMusicClient) {
        spatialInspection?.cancel()
        availableAudioQualities = stream.availableQualities ?? []
        guard let pending = stream.sourcesToInspect, !pending.isEmpty else { return }
        let playbackID = playbackRequest
        spatialInspection = Task { [weak self] in
            await withTaskGroup(of: AudioQuality?.self) { group in
                for (quality, urls) in pending {
                    group.addTask {
                        await client.playableSpatialSource(for: quality, urls: urls) != nil ? quality : nil
                    }
                }
                for await result in group {
                    guard !Task.isCancelled, let self, self.playbackRequest == playbackID,
                          self.api === client else { return }
                    if let result {
                        self.availableAudioQualities = AudioQuality.allCases.filter {
                            $0 == result || self.availableAudioQualities.contains($0)
                        }
                    }
                }
            }
        }
    }

    func changeAudioQuality(to quality: AudioQuality) async {
        preferredAudioQuality = quality
        UserDefaults.standard.set(quality.rawValue, forKey: "playback.audioQuality")
        // The in-flight play operation resolves the latest preference before loading.
        guard !isLocalPlayback, !isResolvingPlayback, let track = player.currentTrack else { return }
        // A restored track has no AVPlayer item yet. Keep its first resume on the
        // full playback path, which refreshes authorization and also fetches lyrics.
        if player.actualQuality == nil {
            if restoredQualityLookup != nil { refreshRestoredQualities(for: track) }
            return
        }
        let requestID = UUID(); audioQualityRequest = requestID
        let playbackID = playbackRequest
        let revision = sessionRevision
        let client = api
        isChangingAudioQuality = true
        defer { if audioQualityRequest == requestID { isChangingAudioQuality = false } }
        do {
            let stream = try await client.stream(track: track, quality: quality)
            guard audioQualityRequest == requestID, playbackRequest == playbackID,
                  revision == sessionRevision, api === client, player.currentTrack?.id == track.id else { return }
            try player.replaceStream(stream)
            showQualities(for: stream, client: client)
            if let notice = stream.qualityNotice { toastMessage = notice }
        } catch {
            guard audioQualityRequest == requestID, playbackRequest == playbackID,
                  revision == sessionRevision, api === client, player.currentTrack?.id == track.id else { return }
            handle(error)
        }
    }
    func dismissError() { errorMessage = nil }
    func clearRecentHistory() {
        recentTracks = []
        UserDefaults.standard.removeObject(forKey: historyKey)
        toastMessage = "已清空本机最近播放"
    }
    private func handle(_ error: any Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
        if case MusicError.unauthorized = error { showLogin = true }
        errorMessage = error.localizedDescription
    }
    private func restorePlayback(owner: String) {
        guard let mark = bookmarks.read(owner: owner) else {
            widgetPublisher.clear()
            return
        }
        playbackOwner = owner
        player.prepare(mark.track, context: mark.queue, bookmark: mark)
        if mark.track.demoResource != nil {
            player.lyrics = DemoCatalog.lyrics
        } else {
            refreshRestoredQualities(for: mark.track)
        }
    }

    private func refreshRestoredQualities(for track: Track) {
        restoredQualityLookup?.cancel()
        let client = api
        let playbackID = playbackRequest
        let preference = preferredAudioQuality
        restoredQualityLookup = Task { [weak self] in
            let stream = try? await client.stream(track: track, quality: preference)
            guard !Task.isCancelled, let self, self.playbackRequest == playbackID,
                  self.api === client, self.player.currentTrack?.id == track.id else { return }
            self.restoredQualityLookup = nil
            if let stream { self.showQualities(for: stream, client: client) }
        }
    }

    private func detachPlayback() {
        restoredQualityLookup?.cancel(); restoredQualityLookup = nil
        spatialInspection?.cancel()
        availableAudioQualities = []
        savePlayback(immediately: true)
        playbackOwner = nil
        lastBookmarkWrite = nil
        player.stop()
        widgetPublisher.clear()
    }

    func savePlayback(immediately: Bool = true) {
        guard let owner = playbackOwner else { return }
        guard let track = player.currentTrack else {
            bookmarks.remove(owner: owner)
            widgetPublisher.clear()
            playbackOwner = nil
            return
        }
        widgetPublisher.update(title: track.title, artist: track.artist, position: player.position,
                               duration: player.duration, isPlaying: player.isPlaying)
        let now = ContinuousClock.now
        if !immediately, let lastBookmarkWrite, now - lastBookmarkWrite < .seconds(5) { return }
        let mark = PlaybackBookmark(owner: owner, track: track, queue: player.queue, position: player.position, duration: player.duration)
        if (try? bookmarks.write(mark)) != nil { lastBookmarkWrite = now }
    }

    private var historyKey: String { isDemo ? "demoRecent" : "recent-\(profile?.id ?? "unknown")" }
    private func restoreHistory() { recentTracks = loadTracks(key: historyKey) }
    private func persistDemoPlaylists() {
        guard isDemo else { return }
        if let data = try? JSONEncoder().encode(playlists) { UserDefaults.standard.set(data, forKey: "demoPlaylists") }
        if let data = try? JSONEncoder().encode(demoPlaylistTracks) { UserDefaults.standard.set(data, forKey: "demoPlaylistTracks") }
    }
    private func loadPlaylists() -> [MusicPlaylist] {
        if let data = UserDefaults.standard.data(forKey: "demoPlaylists"), let items = try? JSONDecoder().decode([MusicPlaylist].self, from: data) { return items }
        return [MusicPlaylist(id: "demo-personal", title: "我的声音收藏", subtitle: "属于你的片刻安静", trackCount: 3, curator: "本机体验歌单", palette: "blue", isOwned: true)]
    }
    private func saveTracks(_ tracks: [Track], key: String) { if let data = try? JSONEncoder().encode(tracks) { UserDefaults.standard.set(data, forKey: key) } }
    private func loadTracks(key: String) -> [Track] {
        guard let data = UserDefaults.standard.data(forKey: key), let tracks = try? JSONDecoder().decode([Track].self, from: data) else { return [] }
        return tracks
    }
}
