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

struct LyricCue: Codable, Sendable {
    var text: String
    var start: Double
    var duration: Double
}

struct LyricHighlight: Equatable {
    var completed = 0
    var currentProgress: Double?
}

struct LyricLine: Codable, Identifiable, Sendable {
    var time: Double
    var text: String
    var translation: String? = nil
    var cues: [LyricCue]? = nil
    var id: Double { time }

    /// QRC can place a line on screen before the singer starts its first word.
    var seekTime: Double {
        cues?.first(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.start ?? time
    }

    /// Source lyrics are sorted by start time. Return the last line which has begun.
    static func activeIndex(in lines: [LyricLine], at position: Double) -> Int? {
        var lower = 0
        var upper = lines.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if lines[middle].time <= position { lower = middle + 1 }
            else { upper = middle }
        }
        return lower > 0 ? lower - 1 : nil
    }

    /// Counts extended grapheme clusters, so an emoji or accented letter lights up as one character.
    func highlight(at position: Double, endingAt end: Double) -> LyricHighlight {
        let timings: [LyricCue]
        if let cues, !cues.isEmpty {
            timings = cues
        } else {
            // Line-only lyrics have no syllable clock. Distribute the characters over the line.
            let duration = end.isFinite && end > time ? end - time : max(2, Double(text.count) * 0.3)
            timings = [LyricCue(text: text, start: time, duration: duration)]
        }
        var completed = 0
        for cue in timings {
            if position < cue.start { break }
            let count = cue.text.count
            if count > 0, position < cue.start + cue.duration, cue.duration > 0 {
                let fraction = (position - cue.start) / cue.duration
                let characterPosition = fraction * Double(count)
                let offset = min(count - 1, Int(characterPosition))
                return LyricHighlight(completed: completed + offset, currentProgress: characterPosition - Double(offset))
            }
            completed += count
        }
        return LyricHighlight(completed: completed)
    }
}

struct HomeResponse: Codable, Sendable { var playlists: [MusicPlaylist]; var tracks: [Track] }
struct PlaylistsResponse: Codable, Sendable { var playlists: [MusicPlaylist]; var nextPage: Int? = nil }
struct TracksResponse: Codable, Sendable { var tracks: [Track]; var hasMore: Bool? = nil; var nextPage: Int? = nil }
struct PlaylistResponse: Codable, Sendable { var playlist: MusicPlaylist; var tracks: [Track]; var hasMore: Bool? = nil; var nextPage: Int? = nil }
struct SearchResponse: Codable, Sendable { var tracks: [Track]; var hasMore: Bool }
/// File variants returned by the regular QQ Music URL service.
enum AudioQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case lowAAC, dataSaver, standard, highAAC, high, lossless, premium, master
    case surround51, surround71, dolbyAtmos, dtsX

    var id: String { rawValue }
    var title: String {
        switch self {
        case .lowAAC: "节省流量"
        case .dataSaver: "流畅"
        case .standard: "标准"
        case .highAAC: "高品质 AAC"
        case .high: "高品质"
        case .lossless: "无损"
        case .premium: "臻品音质"
        case .master: "臻品母带"
        case .surround51: "臻品全景声 5.1"
        case .surround71: "臻品全景声 7.1"
        case .dolbyAtmos: "杜比全景声音源"
        case .dtsX: "DTS:X 音源"
        }
    }
    var detail: String {
        switch self {
        case .lowAAC: "AAC · 48 kbps"
        case .dataSaver: "AAC · 96 kbps"
        case .standard: "MP3 · 128 kbps"
        case .highAAC: "AAC · 192 kbps"
        case .high: "MP3 · 320 kbps"
        case .lossless: "FLAC · 无损"
        case .premium: "FLAC · 臻品"
        case .master: "FLAC · 母带"
        case .surround51: "FLAC · 5.1"
        case .surround71: "Ogg · 7.1"
        case .dolbyAtmos: "Dolby Atmos"
        case .dtsX: "DTS"
        }
    }
    var streamLabel: String { "\(title) · \(detail)" }
    var requiresInspection: Bool {
        switch self {
        case .surround51, .surround71, .dolbyAtmos, .dtsX: true
        default: false
        }
    }
    var fallbackOrder: [Self] {
        let stereo = Self.allCases.filter { !$0.requiresInspection }
        // Keep the requested mix first. Prefer lower data rates before trying a
        // bigger file when the server only offers qualities above the preference.
        if let index = stereo.firstIndex(of: self) {
            return Array(stereo[...index].reversed()) + stereo.dropFirst(index + 1)
        }
        return [self] + stereo.reversed()
    }
    func matchesSpatialTrack(codec: String, channels: UInt32) -> Bool {
        switch self {
        case .surround51: codec == "flac" && channels == 6
        case .surround71: ["flac", "opus", "vorb"].contains(codec) && channels == 8
        case .dolbyAtmos: ["ec-3", "ac-4", "mlpa"].contains(codec)
        case .dtsX: ["dtsx", "dtsy", "dtsh", "dtsl"].contains(codec)
        default: false
        }
    }
    private var fileFormat: (prefix: String, suffix: String) {
        switch self {
        case .lowAAC: ("C200", ".m4a")
        case .dataSaver: ("C400", ".m4a")
        case .standard: ("M500", ".mp3")
        case .highAAC: ("C600", ".m4a")
        case .high: ("M800", ".mp3")
        case .lossless: ("F000", ".flac")
        case .premium: ("Q000", ".flac")
        case .master: ("AI00", ".flac")
        case .surround51: ("Q001", ".flac")
        case .surround71: ("Q003", ".ogg")
        case .dolbyAtmos: ("D004", ".mp4")
        case .dtsX: ("DT03", ".mp4")
        }
    }
    func filename(songMID: String, mediaMID: String) -> String {
        let stem = mediaMID.isEmpty ? songMID + songMID : mediaMID
        return fileFormat.prefix + stem + fileFormat.suffix
    }
    init?(filename: String) {
        let name = filename.lowercased()
        guard let match = Self.allCases.first(where: {
            name.hasPrefix($0.fileFormat.prefix.lowercased()) && name.hasSuffix($0.fileFormat.suffix)
        }) else { return nil }
        self = match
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
    var sourcesToInspect: [AudioQuality: [URL]]? = nil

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
