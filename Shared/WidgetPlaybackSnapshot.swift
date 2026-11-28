import Foundation

nonisolated struct WidgetLyricLine: Codable, Sendable {
    let time: Double
    let text: String
}

/// Only the active song's display data enters the widget container.
nonisolated struct WidgetPlaybackSnapshot: Codable, Sendable {
    let title: String
    let artist: String
    let position: Double
    let duration: Double
    let isPlaying: Bool
    let updatedAt: Date
    var lyrics: [WidgetLyricLine]?

    // Optional so widgets can still display a snapshot saved by an earlier release.
    var album: String? = nil
    var artworkKey: String? = nil
    var wantsPlayback: Bool? = nil

    private var isFromThisBoot: Bool {
        let currentBoot = Date.now.addingTimeInterval(-ProcessInfo.processInfo.systemUptime)
        return updatedAt >= currentBoot
    }

    private var continuesOnThisBoot: Bool {
        isPlaying && wantsPlayback != false && isFromThisBoot
    }

    func showsPause(at date: Date) -> Bool {
        guard (wantsPlayback ?? isPlaying), isFromThisBoot else { return false }
        guard isPlaying, duration > 0 else { return true }
        return date < updatedAt.addingTimeInterval(-position).addingTimeInterval(duration)
    }

    func elapsed(at date: Date) -> Double {
        let advance = continuesOnThisBoot ? max(0, date.timeIntervalSince(updatedAt)) : 0
        return min(max(0, position + advance), duration > 0 ? duration : max(0, position + advance))
    }

    func lyricIndex(at date: Date) -> Int? {
        guard let lyrics else { return nil }
        // Converting a lyric boundary to a Date and back can round a few
        // nanoseconds down, which would otherwise leave the previous line visible.
        let position = elapsed(at: date) + 0.000_001
        var low = 0, high = lyrics.count
        while low < high {
            let mid = low + (high - low) / 2
            if lyrics[mid].time <= position { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? low - 1 : nil
    }

    func playbackInterval(at date: Date) -> ClosedRange<Date>? {
        guard continuesOnThisBoot, position.isFinite, duration.isFinite,
              duration > position, position >= 0 else { return nil }
        let start = updatedAt.addingTimeInterval(-position)
        let end = start.addingTimeInterval(duration)
        return end > date ? start...end : nil
    }

    private static var fileURL: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "SoundIsleWidgetGroup") as? String else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("widget-playback.json", isDirectory: false)
    }

    static func read() -> Self? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func save() -> Bool {
        guard let url = Self.fileURL else { return false }
        do {
            let data = try JSONEncoder().encode(self)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch { return false }
    }

    @discardableResult static func clear() -> Bool {
        guard let fileURL else { return false }
        do {
            try FileManager.default.removeItem(at: fileURL)
            return true
        } catch { return false }
    }
}
