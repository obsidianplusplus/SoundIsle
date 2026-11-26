import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case discover, search, library, profile
    var id: String { rawValue }
    var title: String { switch self { case .discover: "发现"; case .search: "搜索"; case .library: "我的歌单"; case .profile: "我的" } }
    var symbol: String { switch self { case .discover: "sparkles"; case .search: "magnifyingglass"; case .library: "square.stack"; case .profile: "person.crop.circle" } }
}

enum AppTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case mint, ocean, sky, violet, rose, amber, coral, pearl
    var id: String { rawValue }
}

struct Track: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var artworkURL: URL? = nil
    var requiresVIP: Bool = false
    var demoResource: String? = nil
    var palette: String = "mint"
    var durationLabel: String { DurationText.format(duration) }
}

struct MusicPlaylist: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var subtitle: String = ""
    var artworkURL: URL? = nil
    var trackCount: Int = 0
    var curator: String = "QQ 音乐"
    var palette: String = "mint"
    var isOwned: Bool = false
}

struct UserProfile: Codable, Sendable {
    let id: String
    var nickname: String
    var avatarURL: URL? = nil
    var membership: String? = nil
}

struct LyricLine: Codable, Identifiable, Sendable {
    var time: Double
    var text: String
    var translation: String? = nil
    var id: Double { time }
}

struct HomeResponse: Codable, Sendable { var playlists: [MusicPlaylist]; var tracks: [Track] }
struct PlaylistsResponse: Codable, Sendable { var playlists: [MusicPlaylist] }
struct TracksResponse: Codable, Sendable { var tracks: [Track]; var hasMore: Bool? = nil; var nextPage: Int? = nil }
struct PlaylistResponse: Codable, Sendable { var playlist: MusicPlaylist; var tracks: [Track]; var hasMore: Bool? = nil; var nextPage: Int? = nil }
struct SearchResponse: Codable, Sendable { var tracks: [Track]; var hasMore: Bool }
/// Unencrypted formats supported by both QQ's URL service and AVPlayer.
enum AudioQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case dataSaver, standard, high, lossless, premium, master

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dataSaver: "流畅"
        case .standard: "标准"
        case .high: "高品质"
        case .lossless: "无损"
        case .premium: "臻品音质"
        case .master: "臻品母带"
        }
    }
    var detail: String {
        switch self {
        case .dataSaver: "AAC · 96 kbps"
        case .standard: "MP3 · 128 kbps"
        case .high: "MP3 · 320 kbps"
        case .lossless: "FLAC · 无损"
        case .premium: "FLAC · 臻品"
        case .master: "FLAC · 母带"
        }
    }
    var streamLabel: String { "\(title) · \(detail)" }
    var fallbackOrder: [Self] {
        switch self {
        case .dataSaver: [.dataSaver]
        case .standard: [.standard, .dataSaver]
        case .high: [.high, .standard, .dataSaver]
        case .lossless: [.lossless, .high, .standard, .dataSaver]
        case .premium: [.premium, .lossless, .high, .standard, .dataSaver]
        case .master: [.master, .premium, .lossless, .high, .standard, .dataSaver]
        }
    }
    func filename(songMID: String, mediaMID: String) -> String {
        let stem = mediaMID.isEmpty ? songMID + songMID : mediaMID
        return switch self {
        case .dataSaver: "C400\(stem).m4a"
        case .standard: "M500\(stem).mp3"
        case .high: "M800\(stem).mp3"
        case .lossless: "F000\(stem).flac"
        case .premium: "Q000\(stem).flac"
        case .master: "AI00\(stem).flac"
        }
    }
    init?(filename: String) {
        let name = filename.uppercased()
        if name.hasPrefix("C400"), name.hasSuffix(".M4A") { self = .dataSaver }
        else if name.hasPrefix("M500"), name.hasSuffix(".MP3") { self = .standard }
        else if name.hasPrefix("M800"), name.hasSuffix(".MP3") { self = .high }
        else if name.hasPrefix("F000"), name.hasSuffix(".FLAC") { self = .lossless }
        else if name.hasPrefix("Q000"), name.hasSuffix(".FLAC") { self = .premium }
        else if name.hasPrefix("AI00"), name.hasSuffix(".FLAC") { self = .master }
        else { return nil }
    }
}

struct StreamResponse: Codable, Sendable {
    var url: URL
    /// Describes the returned file, never just the user's preference.
    var quality: String
    var urls: [URL]? = nil
    var requestedQuality: AudioQuality? = nil
    var resolvedQuality: AudioQuality? = nil
    var availableQualities: [AudioQuality]? = nil

    var qualityNotice: String? {
        guard let requestedQuality, let resolvedQuality, requestedQuality != resolvedQuality else { return nil }
        return "\(requestedQuality.title)音源暂不可用，已使用\(resolvedQuality.title)播放。"
    }
}
struct LyricsResponse: Codable, Sendable { var lines: [LyricLine] }
struct SMSChallenge: Codable, Sendable {
    var status: String
    var captchaURL: URL? = nil
    var retryAfter: Int? = nil
}

enum RepeatMode: String, CaseIterable {
    case all, one, off
    var symbol: String { self == .one ? "repeat.1" : "repeat" }
    var title: String { switch self { case .all: "列表循环"; case .one: "单曲循环"; case .off: "顺序播放" } }
    var next: Self { switch self { case .all: .one; case .one: .off; case .off: .all } }
}

enum DurationText {
    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int.max) else { return "0:00" }
        let value = Int(seconds)
        return "\(value / 60):\(String(format: "%02d", value % 60))"
    }
}

enum MusicError: LocalizedError {
    case unauthorized, message(String)
    var errorDescription: String? {
        switch self {
        case .unauthorized: "登录已失效，请重新使用手机号登录。"
        case .message(let message): message
        }
    }
}
