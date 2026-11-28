import Foundation

/// Only display metadata and the listening position belong here. A fresh
/// authorized source is resolved when the listener chooses to resume.
struct PlaybackBookmark: Codable {
    var owner: String
    var track: Track
    var queue: [Track]
    var position: Double
    var duration: Double
}

struct PlaybackBookmarkFiles {
    static let guest = "guest"
    static func account(_ id: String) -> String { "account:" + id }
    let directory: URL

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "Playback", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    private func url(for owner: String) -> URL {
        directory.appending(path: owner == Self.guest ? "guest.json" : "account.json")
    }

    func read(owner: String) -> PlaybackBookmark? {
        guard let data = try? Data(contentsOf: url(for: owner)),
              let mark = try? JSONDecoder().decode(PlaybackBookmark.self, from: data),
              mark.owner == owner, mark.duration.isFinite, mark.duration >= 0,
              mark.position.isFinite, mark.position >= 0 else { return nil }
        return mark
    }

    func write(_ mark: PlaybackBookmark) throws {
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = directory
            try folder.setResourceValues(values)
        }
        try JSONEncoder().encode(mark).write(to: url(for: mark.owner), options: .atomic)
    }

    func remove(owner: String) {
        try? FileManager.default.removeItem(at: url(for: owner))
    }
}
