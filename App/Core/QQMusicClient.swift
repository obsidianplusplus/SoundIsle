// SPDX-License-Identifier: GPL-3.0-or-later
// Native URLSession implementation of QQ Music protocol calls. No backend required.
import AVFoundation
import Foundation

struct QQCredential: Codable, Sendable {
    let musicID: String
    let musicKey: String
    let encryptUIN: String
    let loginType: Int
    let rawResponse: Data
}

@MainActor
final class QQMusicClient {
    private(set) var credential: QQCredential? {
        didSet {
            routeCache = nil
            routingRevision = UUID()
        }
    }
    private let session: URLSession
    private let identity = QQDeviceIdentity()
    private var androidSession: (uid: String, sid: String, day: Date)?
    private var preparation: Task<Void, Error>?
    private var songRecords: [String: [String: Any]] = [:]
    private var ownedRecords: [String: [String: Any]] = [:]
    private var generation = 0
    private var routeCache: (hosts: [String], expires: ContinuousClock.Instant)?
    private var routingRevision = UUID()

    typealias AudioTrackInspection = @MainActor (AudioQuality, URL) async throws -> Bool
    private let inspectAudioTrack: AudioTrackInspection

    init(credentialData: Data? = nil, session injectedSession: URLSession? = nil,
         inspectAudioTrack: @escaping AudioTrackInspection = QQMusicClient.inspectSpatialTrack) {
        self.inspectAudioTrack = inspectAudioTrack
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 45
        config.urlCache = nil
        config.httpCookieStorage = nil
        session = injectedSession ?? URLSession(configuration: config)
        if let credentialData { credential = try? JSONDecoder().decode(QQCredential.self, from: credentialData) }
    }

    func restoreCredential(_ data: Data) throws {
        let candidate = try JSONDecoder().decode(QQCredential.self, from: data)
        guard Int64(candidate.musicID) ?? 0 > 0, !candidate.musicKey.isEmpty else { throw MusicError.unauthorized }
        credential = candidate
    }

    func exportCredential() -> Data? { credential.flatMap { try? JSONEncoder().encode($0) } }

    func sendSMS(phone: String, countryCode: String) async throws -> SMSChallenge {
        try validatePhone(phone, countryCode: countryCode)
        let response = try await cgi(module: "music.login.LoginServer", method: "SendPhoneAuthCode",
            param: ["tmeAppid": "qqmusic", "areaCode": countryCode, "phoneNo": phone],
            comm: ["tmeLoginMethod": "3"], raw: true)
        let code = response.int("code", default: -1)
        switch code {
        case 0: return SMSChallenge(status: "sent", retryAfter: 60)
        case 20276:
            return SMSChallenge(status: "captcha", captchaURL: Self.url(response.dict("data").string("securityURL")), retryAfter: 60)
        case 100001, 104604: return SMSChallenge(status: "rateLimited", retryAfter: 60)
        default: throw serviceError(code)
        }
    }

    func login(phone: String, code: String, countryCode: String) async throws -> UserProfile {
        try validatePhone(phone, countryCode: countryCode)
        guard (4...8).contains(code.count), code.allSatisfy(\.isNumber) else {
            throw MusicError.message("请输入短信中的验证码。")
        }
        let currentGeneration = generation
        let response = try await cgi(module: "music.login.LoginServer", method: "Login",
            param: ["code": code, "loginMode": 1, "phoneNo": phone],
            comm: ["tmeLoginMethod": "3", "tmeLoginType": "0"])
        // Login can report a business failure inside data even when req_0.code is 0.
        // Validate it before accepting any account fields included in that response.
        let loginCode = response.int("code", default: 0)
        guard loginCode == 0 else { throw serviceError(loginCode) }
        let musicID = response.string("str_musicid").nonempty ?? response.string("musicid")
        let key = response.string("musickey")
        guard Int64(musicID) ?? 0 > 0, !key.isEmpty else {
            throw MusicError.message("QQ 音乐没有返回有效登录凭证，请确认手机号已绑定 QQ 音乐账号。")
        }
        try Task.checkCancellation()
        guard currentGeneration == generation else { throw CancellationError() }
        credential = QQCredential(musicID: musicID, musicKey: key, encryptUIN: response.string("encryptUin"),
            loginType: response["loginType"] != nil ? response.int("loginType") : (key.hasPrefix("W_X") ? 1 : 2),
            rawResponse: try JSONSerialization.data(withJSONObject: response))
        let user = try await profile()
        guard currentGeneration == generation else { throw CancellationError() }
        return user
    }

    func profile() async throws -> UserProfile {
        let auth = try requireCredential()
        guard !auth.encryptUIN.isEmpty else { throw MusicError.message("账号资料缺少标识，请重新登录。") }
        let response = try await cgi(module: "music.UnifiedHomepage.UnifiedHomepageSrv", method: "GetHomepageHeader",
            param: ["uin": auth.encryptUIN, "IsQueryTabDetail": 1])
        let base = response.dict("Info").dict("BaseInfo")
        guard !base.string("Name").isEmpty else { throw MusicError.message("QQ 音乐暂未返回完整账号资料。") }
        var membership: String?
        do {
            let vip = try await cgi(module: "VipLogin.VipLoginInter", method: "vip_login_base", param: [:])
            let flags = vip.dict("identity")
            if vip.int("svip") > 0 { membership = "超级会员" }
            else if flags.int("HugeVip") > 0 { membership = "豪华绿钻" }
            else if flags.int("vip") > 0 { membership = "绿钻会员" }
        } catch is CancellationError { throw CancellationError() }
        catch { /* Profile data is independently useful if the VIP endpoint is unavailable. */ }
        return UserProfile(id: auth.musicID, nickname: Self.clean(base.string("Name")),
            avatarURL: Self.url(base.string("Avatar")), membership: membership)
    }

    func logout() async throws {
        generation += 1
        let previous = credential
        credential = nil
        songRecords.removeAll()
        ownedRecords.removeAll()
        if let previous {
            _ = try await cgi(module: "music.login.LoginServer", method: "Logout", param: [:], credential: previous)
        }
    }

    func home() async throws -> HomeResponse {
        let lists = try await cgi(module: "music.playlist.PlaylistSquare", method: "GetRecommendFeed",
                                  param: ["From": 0, "Size": 12])
        let songs = try await cgi(module: "music.radioProxy.MbTrackRadioSvr", method: "get_radio_track",
            param: ["id": 99, "num": 5, "from": 0, "scene": 0, "song_ids": []])
        let playlists = lists.array("List").compactMap { item -> MusicPlaylist? in
            let basic = item.dict("Playlist").dict("basic")
            return basic.isEmpty ? nil : makePlaylist(basic)
        }
        return HomeResponse(playlists: playlists, tracks: remember(songs.array("tracks")))
    }

    func playlists(page: Int = 1) async throws -> PlaylistsResponse {
        let auth = try requireCredential()
        var result: [MusicPlaylist] = []
        if page == 1 {
            let created = try await cgi(module: "music.musicasset.PlaylistBaseRead", method: "GetPlaylistByUin",
                param: ["uin": auth.musicID])
            let owned = created.array("v_playlist")
            ownedRecords = Dictionary(owned.map { ($0.string("tid").nonempty ?? $0.string("id"), $0) }, uniquingKeysWith: { _, new in new })
            result = owned.map { makePlaylist($0, owned: true) }
        }
        let favourite = try await cgi(module: "music.musicasset.PlaylistFavRead", method: "CgiGetPlaylistFavInfo",
            param: ["uin": auth.encryptUIN, "offset": max(0, page - 1) * 100, "size": 100])
        let items = favourite.array("v_list")
        var seen = Set(result.map(\.id))
        for raw in items {
            let playlist = makePlaylist(raw)
            if seen.insert(playlist.id).inserted { result.append(playlist) }
        }
        let next = favourite.int("hasmore") != 0 && !items.isEmpty ? page + 1 : nil
        return PlaylistsResponse(playlists: result, nextPage: next)
    }

    func playlist(id: String, page: Int = 1) async throws -> PlaylistResponse {
        guard let numericID = Int64(id), numericID > 0 else { throw MusicError.message("歌单编号无效。") }
        let result = try await cgi(module: "music.srfDissInfo.DissInfo", method: "CgiGetDiss",
            param: ["disstid": numericID, "dirid": 0, "tag": 1, "song_begin": max(0, page - 1) * 100,
                    "song_num": 100, "userinfo": 1, "orderlist": 1, "onlysonglist": 0])
        var playlist = makePlaylist(result.dict("dirinfo"), owned: ownedRecords[id] != nil)
        playlist.trackCount = result.int("total_song_num")
        return PlaylistResponse(playlist: playlist, tracks: remember(result.array("songlist")),
            hasMore: result.int("hasmore") != 0, nextPage: result.int("hasmore") != 0 ? page + 1 : nil)
    }

    func search(query: String, page: Int) async throws -> SearchResponse {
        let word = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return SearchResponse(tracks: [], hasMore: false) }
        let result = try await cgi(module: "music.search.SearchCgiService", method: "DoSearchForQQMusicMobile",
            param: ["searchid": Self.searchID(), "query": word, "search_type": 0, "num_per_page": 30,
                    "page_num": max(1, page), "highlight": 0, "grp": 1, "selectors": [:], "vec_selectors": []])
        return SearchResponse(tracks: remember(result.dict("body").array("item_song")),
            hasMore: result.dict("meta").int("nextpage", default: -1) != -1)
    }

    func likes(page: Int = 1) async throws -> TracksResponse {
        let auth = try requireCredential()
        let result = try await cgi(module: "music.srfDissInfo.DissInfo", method: "CgiGetDiss",
            param: ["disstid": 0, "dirid": 201, "tag": 1, "song_begin": max(0, page - 1) * 100,
                    "song_num": 100, "userinfo": 1, "orderlist": 1, "enc_host_uin": auth.encryptUIN])
        return TracksResponse(tracks: remember(result.array("songlist")), hasMore: result.int("hasmore") != 0,
            nextPage: result.int("hasmore") != 0 ? page + 1 : nil)
    }

    func setLike(track: Track, liked: Bool) async throws {
        _ = try requireCredential()
        let song = try await songRecord(track.id)
        _ = try await writeSongs(dirID: 201, tid: 0, songs: [song], remove: !liked)
    }

    func stream(track: Track, quality: AudioQuality = .standard) async throws -> StreamResponse {
        let account = try requireCredential()
        let revision = routingRevision
        let song = try await songRecord(track.id)
        guard revision == routingRevision else { throw CancellationError() }
        let media = song.dict("file").string("media_mid")
        let qualities = AudioQuality.allCases
        let names = qualities.map { $0.filename(songMID: track.id, mediaMID: media) }
        let guid = Self.guid()
        // Same upstream batch request as song.get_song_urls: authorization is
        // evaluated independently for each ordinary (non-encrypted) file.
        let result = try await cgi(module: "music.vkey.GetVkey", method: "UrlGetVkey",
            param: ["uin": account.musicID, "filename": names, "guid": guid,
                    "songmid": Array(repeating: track.id, count: qualities.count),
                    "songtype": Array(repeating: song.int("type"), count: qualities.count), "ctx": 0])
        guard revision == routingRevision else { throw CancellationError() }
        let authorizedPaths = result.array("midurlinfo").compactMap { item in
            item.int("result", default: -1) == 0 ? item.string("purl").nonempty : nil
        }
        guard !authorizedPaths.isEmpty else {
            throw MusicError.message("这首歌暂不可播放，请检查会员权益、版权地区或设备限制。")
        }
        let advertisedHosts = result["sip"] as? [String] ?? []
        let needsDispatch = authorizedPaths.contains { path in
            QQMediaEndpoint.candidates(path: path, roots: advertisedHosts, includeFallback: false).isEmpty
        }
        let dispatchHosts = needsDispatch ? await supplementaryPlaybackHosts(guid: guid) : []
        try Task.checkCancellation()
        guard revision == routingRevision else { throw CancellationError() }
        var sources: [AudioQuality: [URL]] = [:]
        for path in authorizedPaths {
            let candidates = QQMediaEndpoint.candidates(path: path, roots: advertisedHosts + dispatchHosts)
            // Infer from the returned file so an upstream fallback cannot be
            // advertised as lossless merely because lossless was requested.
            guard let filename = candidates.first?.lastPathComponent,
                  let actual = AudioQuality(filename: filename) else { continue }
            if sources[actual] == nil { sources[actual] = candidates }
        }
        var pending = sources.filter { $0.key.requiresInspection }
        sources = sources.filter { !$0.key.requiresInspection }
        let remainingMixes = qualities.filter { $0.requiresInspection && $0 != quality }
        var selection: AudioQuality?
        for option in quality.fallbackOrder + remainingMixes {
            try Task.checkCancellation()
            if let urls = pending.removeValue(forKey: option),
               let playable = await playableSpatialSource(for: option, urls: urls) {
                sources[option] = [playable] + urls.filter { $0 != playable }
            }
            if sources[option] != nil { selection = option; break }
        }
        guard revision == routingRevision else { throw CancellationError() }
        guard let resolved = selection, let candidates = sources[resolved] else {
            throw MusicError.message("这首歌暂不可播放，请检查会员权益、版权地区或设备限制。")
        }
        guard let preferred = candidates.first else {
            throw MusicError.message("QQ 音乐没有提供可用的音频地址。")
        }
        return StreamResponse(url: preferred, quality: resolved.streamLabel, urls: candidates,
            requestedQuality: quality, resolvedQuality: resolved,
            availableQualities: qualities.filter { sources[$0] != nil }, sourcesToInspect: pending)
    }

    private func supplementaryPlaybackHosts(guid: String) async -> [String] {
        if let routeCache, ContinuousClock.now < routeCache.expires { return routeCache.hosts }
        return await withTaskGroup(of: [String].self) { group in
            group.addTask { await self.playbackHosts(guid: guid) }
            group.addTask {
                try? await Task.sleep(for: .milliseconds(1_250))
                return []
            }
            let hosts = await group.next() ?? []
            group.cancelAll()
            return hosts
        }
    }

    private func playbackHosts(guid: String) async -> [String] {
        let revision = routingRevision
        let dispatch = try? await cgi(module: "music.audioCdnDispatch.cdnDispatch", method: "GetCdnDispatch",
            param: ["guid": guid, "uid": "0", "use_new_domain": 1, "use_ipv6": 1])
        guard let dispatch, revision == routingRevision, !Task.isCancelled else { return [] }
        let hosts = (dispatch["sip"] as? [String] ?? []).filter { QQMediaEndpoint.secureRoot($0) != nil }
        let lifetime = min(60, dispatch.int("cacheTime", default: 60), dispatch.int("expiration", default: 60))
        if !hosts.isEmpty, lifetime > 0 {
            // Store routing only. A fresh track still needs its own returned authorization.
            routeCache = (hosts, ContinuousClock.now + .seconds(lifetime))
        }
        return hosts
    }

    /// Only the selected mix is inspected before playback. Additional authorized
    /// mixes can be inspected while the current song is already playing.
    func playableSpatialSource(for quality: AudioQuality, urls: [URL]) async -> URL? {
        for url in urls.prefix(2) {
            guard !Task.isCancelled else { return nil }
            do { return try await inspectAudioTrack(quality, url) ? url : nil }
            catch { continue } // A transport failure may only affect one CDN.
        }
        return nil
    }

    static func inspectSpatialTrack(_ quality: AudioQuality, url: URL) async throws -> Bool {
        let asset = AVURLAsset(url: url)
        // Restrict the delay even when a media server accepts the connection but stalls.
        let timeout = Task {
            try await Task.sleep(for: .seconds(3))
            asset.cancelLoading()
        }
        defer { timeout.cancel() }
        return try await withTaskCancellationHandler {
            guard try await asset.load(.isPlayable) else { return false }
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            var hasMatchingTrack = false
            for track in tracks {
                guard try await track.load(.isEnabled) else { continue }
                let (playable, decodable, descriptions) = try await track.load(.isPlayable, .isDecodable, .formatDescriptions)
                // An MP4 with only a playable stereo fallback must not advertise DTS or Dolby.
                guard playable, decodable, !descriptions.isEmpty, descriptions.allSatisfy({ description in
                    guard let format = description.audioStreamBasicDescription else { return false }
                    let bytes = withUnsafeBytes(of: format.mFormatID.bigEndian) { Array($0) }
                    let codec = String(decoding: bytes, as: UTF8.self)
                    return quality.matchesSpatialTrack(codec: codec, channels: format.mChannelsPerFrame)
                }) else { return false }
                hasMatchingTrack = true
            }
            return hasMatchingTrack
        } onCancel: { asset.cancelLoading() }
    }

    func lyrics(track: Track) async throws -> LyricsResponse {
        let requestGeneration = generation
        do {
            let result = try await fetchLyrics(track: track, wordTimed: true)
            if !result.lines.isEmpty { return result }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Some songs expose only the ordinary LRC endpoint.
        }
        try Task.checkCancellation()
        guard generation == requestGeneration else { throw CancellationError() }
        return try await fetchLyrics(track: track, wordTimed: false)
    }

    private func fetchLyrics(track: Track, wordTimed: Bool) async throws -> LyricsResponse {
        let result = try await cgi(module: "music.musichallSong.PlayLyricInfo", method: "GetPlayLyricInfo",
            param: ["songMid": track.id, "crypt": 1, "lrc_t": 0, "qrc": wordTimed ? 1 : 0, "qrc_t": 0,
                    "roma": 0, "roma_t": 0, "trans": 1, "trans_t": 0,
                    "needSingingAnnotations": false, "type": 1])
        let plain = try QQRequestSigner.decodeLyric(result.string("lyric"))
        let lines = QQRequestSigner.parseLyrics(plain)
        let translated = (try? QQRequestSigner.decodeLyric(result.string("trans"))) ?? ""
        return LyricsResponse(lines: QQRequestSigner.addingTranslations(QQRequestSigner.parseLyrics(translated), to: lines))
    }

    func createPlaylist(title: String) async throws -> MusicPlaylist {
        _ = try requireCredential()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 80 else { throw MusicError.message("歌单名称须为 1 至 80 个字。") }
        let data = try await cgi(module: "music.musicasset.PlaylistBaseWrite", method: "AddPlaylist", param: ["dirName": name])
        let result = data.dict("result")
        guard data.int("retCode", default: -1) == 0, result.int("tid") > 0 else { throw MusicError.message("QQ 音乐未确认创建歌单。") }
        let id = result.string("tid")
        ownedRecords[id] = ["tid": id, "dirId": result.int("dirId"), "dirName": result.string("dirName")]
        return MusicPlaylist(id: id, title: Self.clean(result.string("dirName")), isOwned: true)
    }

    func deletePlaylist(_ playlist: MusicPlaylist) async throws {
        let record = try await ownedRecord(playlist.id)
        let data = try await cgi(module: "music.musicasset.PlaylistBaseWrite", method: "DelPlaylist",
                                  param: ["dirId": record.int("dirId", default: record.int("dirid"))])
        guard data.int("retCode", default: -1) == 0, data.dict("result").int("dirId") > 0 else {
            throw MusicError.message("QQ 音乐未确认删除歌单。")
        }
        ownedRecords.removeValue(forKey: playlist.id)
    }

    func addToPlaylist(track: Track, playlist: MusicPlaylist) async throws {
        let target = try await ownedRecord(playlist.id)
        let song = try await songRecord(track.id)
        _ = try await writeSongs(dirID: target.int("dirId", default: target.int("dirid")),
            tid: Int64(playlist.id) ?? 0, songs: [song], remove: false)
    }

    func removeFromPlaylist(track: Track, playlist: MusicPlaylist) async throws {
        let target = try await ownedRecord(playlist.id)
        let song = try await songRecord(track.id)
        _ = try await writeSongs(dirID: target.int("dirId", default: target.int("dirid")),
            tid: Int64(playlist.id) ?? 0, songs: [song], remove: true)
    }

    private func writeSongs(dirID: Int, tid: Int64, songs: [[String: Any]], remove: Bool) async throws -> Bool {
        let records = songs.map { song -> [String: Any] in
            let type = song.int("type")
            let writeType = (type == 0 || type == 1) ? 0 : ([5, 111, 112, 113].contains(type) ? type : 1)
            return ["songId": song.int("id"), "songType": writeType]
        }
        let response = try await cgi(module: "music.musicasset.PlaylistDetailWrite", method: remove ? "DelSonglist" : "AddSonglist",
            param: ["dirId": dirID, "tid": tid, "bFmtUtf8": true, "v_songInfo": records])
        guard response.int("retCode", default: -1) == 0 else { throw MusicError.message("QQ 音乐未确认歌单修改，请稍后重试。") }
        return true
    }

    private func ownedRecord(_ id: String) async throws -> [String: Any] {
        let auth = try requireCredential()
        // Re-fetch account ownership before every destructive or account write operation.
        let response = try await cgi(module: "music.musicasset.PlaylistBaseRead", method: "GetPlaylistByUin",
                                     param: ["uin": auth.musicID])
        let records = response.array("v_playlist")
        ownedRecords = Dictionary(records.map { ($0.string("tid").nonempty ?? $0.string("id"), $0) },
                                  uniquingKeysWith: { _, new in new })
        guard let record = ownedRecords[id], record.int("dirId", default: record.int("dirid")) > 0,
              record.int("dirId", default: record.int("dirid")) != 201 else {
            throw MusicError.message("只能修改自己创建的普通歌单。")
        }
        return record
    }

    private func songRecord(_ mid: String) async throws -> [String: Any] {
        if let cached = songRecords[mid] { return cached }
        let result = try await cgi(module: "music.trackInfo.UniformRuleCtrl", method: "CgiGetTrackInfo",
            param: ["ctx": 0, "client": 1, "types": [0], "modify_stamp": [0], "mids": [mid]])
        guard let song = result.array("tracks").first, song.int("id") > 0 else {
            throw MusicError.message("QQ 音乐暂时未返回歌曲资料。")
        }
        songRecords[mid] = song
        return song
    }

    private func remember(_ songs: [[String: Any]]) -> [Track] {
        songs.compactMap { song in
            let mid = song.string("mid")
            guard !mid.isEmpty else { return nil }
            songRecords[mid] = song
            let album = song.dict("album")
            let albumMID = album.string("mid").nonempty ?? album.string("pmid")
            let artwork = albumMID.isEmpty ? nil : Self.url("https://y.gtimg.cn/music/photo_new/T002R800x800M000\(albumMID).jpg")
            return Track(id: mid, title: Self.clean(song.string("title").nonempty ?? song.string("name")),
                artist: song.array("singer").map { Self.clean($0.string("name")) }.joined(separator: " / "),
                album: Self.clean(album.string("name")), duration: Double(song.int("interval")),
                artworkURL: artwork, requiresVIP: song.dict("pay").int("pay_play") > 0)
        }
    }

    private func makePlaylist(_ raw: [String: Any], owned: Bool = false) -> MusicPlaylist {
        let id = raw.string("tid").nonempty ?? raw.string("id").nonempty ?? raw.string("dissid")
        let title = raw.string("title").nonempty ?? raw.string("dirName").nonempty ?? raw.string("dissname").nonempty ?? raw.string("name")
        let cover = raw.string("picurl").nonempty ?? raw.string("picUrl").nonempty ?? raw.string("cover").nonempty ?? raw.dict("cover").string("default_url")
        let curator = raw.string("nick").nonempty ?? raw.string("nickname").nonempty ?? raw.dict("creator").string("nick").nonempty ?? "QQ 音乐"
        return MusicPlaylist(id: id, title: Self.clean(title), subtitle: Self.clean(raw.string("desc")),
            artworkURL: Self.url(cover), trackCount: raw.int("songnum", default: raw.int("songNum", default: raw.int("song_cnt"))),
            curator: Self.clean(curator), isOwned: owned)
    }

    private func requireCredential() throws -> QQCredential {
        guard let credential else { throw MusicError.unauthorized }
        return credential
    }

    private func validatePhone(_ phone: String, countryCode: String) throws {
        guard (8...15).contains(phone.count), phone.allSatisfy(\.isNumber),
              let area = Int(countryCode), (1...999).contains(area) else {
            throw MusicError.message("请输入有效的手机号和国家或地区代码。")
        }
    }

    private func prepare() async throws {
        if let cached = androidSession, Calendar.current.isDateInToday(cached.day) { return }
        if let preparation { return try await preparation.value }
        let work = Task { @MainActor in
            let qimei = try await identity.qimei(using: session)
            let comm = baseComm(q36: qimei.q36, credential: nil, deviceSession: nil)
            let previous = androidSession
            let result = try await postCGI(module: "music.getSession.session", method: "GetSession",
                param: ["uid": previous?.uid ?? "", "vkey": 0, "caller": previous == nil ? 2 : 1], comm: comm)
            let value = result.dict("session")
            guard !value.string("uid").isEmpty, !value.string("sid").isEmpty else {
                throw MusicError.message("QQ 音乐未能创建本机协议会话，请稍后重试。")
            }
            androidSession = (value.string("uid"), value.string("sid"), Date())
        }
        preparation = work
        defer { preparation = nil }
        try await work.value
    }

    private func cgi(module: String, method: String, param: [String: Any], comm: [String: String] = [:],
                     credential override: QQCredential? = nil, raw: Bool = false) async throws -> [String: Any] {
        try Task.checkCancellation()
        try await prepare()
        let qimei = try await identity.qimei(using: session)
        var headers = baseComm(q36: qimei.q36, credential: override ?? credential, deviceSession: androidSession)
        headers.merge(comm, uniquingKeysWith: { _, new in new })
        let response = try await postCGI(module: module, method: method, param: param, comm: headers, raw: raw)
        try Task.checkCancellation()
        return response
    }

    private func baseComm(q36: String, credential: QQCredential?, deviceSession: (uid: String, sid: String, day: Date)?) -> [String: String] {
        var comm = ["ct": "11", "cv": "20090008", "v": "20090008", "chid": "10003505",
            "tmeAppID": "qqmusic", "traceid": "10002_\(credential?.musicID ?? identity.openUDID)_\(Int(Date().timeIntervalSince1970))",
            "QIMEI36": q36, "OpenUDID": identity.openUDID, "udid": identity.openUDID,
            "OpenUDID2": identity.openUDID2, "aid": identity.androidID,
            "os_ver": identity.osVersion, "phonetype": identity.model]
        if let credential {
            comm["qq"] = credential.musicID
            comm["authst"] = credential.musicKey
            if credential.loginType != 0 { comm["tmeLoginType"] = String(credential.loginType) }
        }
        if let deviceSession { comm["uid"] = deviceSession.uid; comm["sid"] = deviceSession.sid }
        return comm
    }

    private func postCGI(module: String, method: String, param: [String: Any], comm: [String: String],
                         raw: Bool = false, signed: Bool = false) async throws -> [String: Any] {
        let payload: [String: Any] = ["comm": comm, "req_0": ["module": module, "method": method, "param": param]]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .withoutEscapingSlashes])
        var components = URLComponents(string: signed ? "https://u.y.qq.com/cgi-bin/musics.fcg" : "https://u.y.qq.com/cgi-bin/musicu.fcg")!
        if signed {
            components.queryItems = [URLQueryItem(name: "_", value: String(Int(Date().timeIntervalSince1970 * 1000))),
                                    URLQueryItem(name: "sign", value: QQRequestSigner.zzc(data))]
        }
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("QQMusic 20090008(android \(identity.osVersion))", forHTTPHeaderField: "User-Agent")
        let (result, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw MusicError.message("暂时无法连接 QQ 音乐，请检查网络后重试。")
        }
        guard let envelope = try JSONSerialization.jsonObject(with: result) as? [String: Any] else {
            throw MusicError.message("QQ 音乐返回的数据格式无法识别。")
        }
        let topCode = envelope.int("code", default: -1)
        guard topCode == 0 else { throw serviceError(topCode) }
        guard let item = envelope["req_0"] as? [String: Any] else {
            throw MusicError.message("QQ 音乐没有返回所请求的数据。")
        }
        let code = item.int("code", default: -1)
        if code == 2000 && !signed {
            return try await postCGI(module: module, method: method, param: param, comm: comm, raw: raw, signed: true)
        }
        if raw { return item }
        guard code == 0 else { throw serviceError(code) }
        return item.dict("data")
    }

    private func serviceError(_ code: Int) -> MusicError {
        switch code {
        case 1000, 104400, 104401: return .unauthorized
        case 20271: return .message("验证码错误或已过期，请检查后重试。")
        case 20272, 20274: return .message("这个手机号尚未正确绑定 QQ 音乐账号，请先在官方客户端完成绑定。")
        case 20279: return .message("QQ 音乐登录设备已达上限，请在官方客户端管理设备。")
        case 20277, 20278, 20450: return .message("QQ 音乐暂不允许该账号登录，请前往官方客户端检查账号状态。")
        case 2001, 20276: return .message("QQ 音乐要求安全验证，请重新获取验证码并完成官方验证。")
        case 100001, 104604: return .message("操作过于频繁，请稍后重试。")
        case 104003, 104004, 104013: return .message("歌曲播放受到会员、版权或设备限制。")
        default: return .message("QQ 音乐未完成此次请求（错误码 \(code)），请稍后重试。")
        }
    }

    private static func searchID() -> String {
        let value = UInt64.random(in: 1...20) * 18_014_398_509_481_984
            + UInt64.random(in: 0...4_194_304) * 4_294_967_296
            + UInt64(Date().timeIntervalSince1970 * 1000).quotientAndRemainder(dividingBy: 86_400_000).remainder
        return String(value)
    }

    private static func guid() -> String { String(UInt64.random(in: 1_000_000_000...9_999_999_999)) }
    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
    }
    private static func url(_ text: String) -> URL? {
        var value = text.hasPrefix("//") ? "https:" + text : text
        if value.hasPrefix("http://") { value = "https://" + value.dropFirst(7) }
        guard let url = URL(string: value), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}

/// QQ sometimes dispatches plain HTTP nodes as IP/virtual-host/path. Upgrading
/// that IP to HTTPS breaks hostname validation; select DNS authorities instead.
enum QQMediaEndpoint {
    static func candidates(path: String, roots: [String], includeFallback: Bool = true) -> [URL] {
        guard let asset = URLComponents(string: path), asset.user == nil, asset.password == nil,
              asset.fragment == nil,
              asset.scheme == nil || ["http", "https"].contains(asset.scheme?.lowercased() ?? "") else { return [] }
        var assetPath = asset.percentEncodedPath
        var embeddedHost: String?
        // An absolute vkey URL can carry the same IP/virtual-host representation.
        if let embedded = splitEmbeddedHost(assetPath) {
            embeddedHost = embedded.host
            assetPath = embedded.path
        }
        guard !assetPath.isEmpty, !assetPath.split(separator: "/").contains("..") else { return [] }

        var ranked: [(rank: Int, index: Int, url: URL)] = []
        if var direct = URLComponents(string: path), let host = direct.host?.lowercased(), isMediaHost(host),
           ["http", "https"].contains(direct.scheme?.lowercased() ?? ""),
           direct.port == nil || direct.port == 80 || direct.port == 443 {
            direct.scheme = "https"
            direct.port = nil
            if let url = direct.url { ranked.append((-1, 0, url)) }
        }
        for (index, root) in roots.enumerated() {
            guard let route = secureRoot(root) else { continue }
            var base = route.components
            let prefix = base.percentEncodedPath.hasSuffix("/") ? base.percentEncodedPath : base.percentEncodedPath + "/"
            base.percentEncodedPath = prefix + assetPath.drop(while: { $0 == "/" })
            base.percentEncodedQuery = asset.percentEncodedQuery
            if let url = base.url { ranked.append((route.rank, index, url)) }
        }
        // This HTTPS fallback is also the upstream library's documented media domain.
        // The CDN test object verified TLS and Range support on it during diagnosis.
        if includeFallback {
            let fallbackHosts = ["isure.stream.qqmusic.qq.com"] + (embeddedHost.map { [$0] } ?? [])
            for (index, host) in fallbackHosts.enumerated() {
                var base = URLComponents()
                base.scheme = "https"
                base.host = host
                base.percentEncodedPath = "/" + assetPath.drop(while: { $0 == "/" })
                base.percentEncodedQuery = asset.percentEncodedQuery
                if let url = base.url { ranked.append((index == 0 ? 2 : 3, roots.count + index, url)) }
            }
        }
        var seen: Set<String> = []
        return ranked.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .compactMap { seen.insert($0.url.absoluteString).inserted ? $0.url : nil }
    }

    fileprivate static func secureRoot(_ string: String) -> (components: URLComponents, rank: Int)? {
        guard var base = URLComponents(string: string), base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil,
              ["http", "https"].contains(base.scheme?.lowercased() ?? ""),
              base.port == nil || base.port == 80 || base.port == 443 else { return nil }
        var rank = base.scheme?.lowercased() == "https" ? 0 : 1
        // A valid media authority can proxy another host in its path.
        if let host = base.host?.lowercased(), isMediaHost(host) {
            base.host = host
        } else if let embedded = splitEmbeddedHost(base.percentEncodedPath) {
            base.host = embedded.host
            base.percentEncodedPath = embedded.path
            rank = 3
        } else {
            return nil
        }
        base.scheme = "https"
        base.port = nil
        return (base, rank)
    }

    private static func isMediaHost(_ host: String) -> Bool {
        // Restrict media rebasing to known Tencent music authorities. Numeric IPs,
        // deceptive suffixes, general web redirects, and third-party hosts are excluded.
        host == "aqqmusic.tc.qq.com" || host == "amobile.music.tc.qq.com" ||
            host.hasSuffix(".stream.qqmusic.qq.com")
    }

    private static func splitEmbeddedHost(_ path: String) -> (host: String, path: String)? {
        let trimmed = path.drop(while: { $0 == "/" })
        guard let slash = trimmed.firstIndex(of: "/") else { return nil }
        let host = String(trimmed[..<slash]).lowercased()
        guard isMediaHost(host) else { return nil }
        return (host, String(trimmed[slash...]))
    }
}

private extension Dictionary where Key == String, Value == Any {
    func dict(_ key: String) -> [String: Any] { self[key] as? [String: Any] ?? [:] }
    func array(_ key: String) -> [[String: Any]] { self[key] as? [[String: Any]] ?? [] }
    func string(_ key: String) -> String {
        if let value = self[key] as? String { return value }
        if let value = self[key] as? NSNumber { return value.stringValue }
        return ""
    }
    func int(_ key: String, default fallback: Int = 0) -> Int {
        if let value = self[key] as? NSNumber { return value.intValue }
        if let value = self[key] as? String { return Int(value) ?? fallback }
        return fallback
    }
}

private extension String {
    var nonempty: String? { isEmpty ? nil : self }
}
