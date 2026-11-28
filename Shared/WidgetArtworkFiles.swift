import Foundation
import UIKit

nonisolated enum WidgetArtworkFiles {
    static var directory: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "SoundIsleWidgetGroup") as? String else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appending(path: "Library/Caches/NowPlayingArtwork", directoryHint: .isDirectory)
    }

    static func file(for key: String?) -> URL? {
        guard let key, key.utf8.count == 64, key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return directory?.appending(path: key + ".jpg", directoryHint: .notDirectory)
    }

    static func image(for key: String?) -> UIImage? {
        guard let url = file(for: key) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
