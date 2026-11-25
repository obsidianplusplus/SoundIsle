import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case discover, search, library, profile
    var id: String { rawValue }
    var title: String { switch self { case .discover: "发现"; case .search: "搜索"; case .library: "我的歌单"; case .profile: "我的" } }
    var symbol: String { switch self { case .discover: "sparkles"; case .search: "magnifyingglass"; case .library: "square.stack"; case .profile: "person.crop.circle" } }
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
struct StreamResponse: Codable, Sendable { var url: URL; var quality: String; var urls: [URL]? = nil }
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
