import Foundation

/// The widget extension only needs the visible track label and playback clock.
nonisolated struct WidgetPlaybackSnapshot: Codable, Sendable {
    let title: String
    let artist: String
    let position: Double
    let duration: Double
    let isPlaying: Bool
    let updatedAt: Date

    func playbackInterval(at date: Date) -> ClosedRange<Date>? {
        let currentBoot = Date.now.addingTimeInterval(-ProcessInfo.processInfo.systemUptime)
        guard isPlaying, updatedAt >= currentBoot, position.isFinite, duration.isFinite,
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

    static func clear() {
        guard let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }
}
