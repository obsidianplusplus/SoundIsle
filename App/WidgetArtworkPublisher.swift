import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WidgetKit

@MainActor
final class WidgetArtworkPublisher {
    private var currentURL: URL?
    private var currentKey: String?
    private var fetch: Task<Void, Never>?
    private var retryAfter: Date?
    private var initialized = false

    func update(url: URL?) -> String? {
        let changed = !initialized || url != currentURL
        if !changed, retryAfter.map({ $0 <= Date.now }) != true { return currentKey }
        initialized = true
        retryAfter = nil
        if changed {
            fetch?.cancel()
            currentURL = url
            currentKey = url.flatMap(Self.publicCoverKey)
            discardArtwork(except: currentKey)
        }
        guard let url, let key = currentKey, let file = WidgetArtworkFiles.file(for: key),
              !FileManager.default.fileExists(atPath: file.path) else { return currentKey }

        fetch = Task {
            do {
                let prepared = try await Self.downloadCover(from: url)
                defer { try? FileManager.default.removeItem(at: prepared) }
                try Task.checkCancellation()
                guard currentKey == key else { return }
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: prepared, to: file)
                WidgetCenter.shared.reloadTimelines(ofKind: "SoundIsleCover")
                WidgetCenter.shared.reloadTimelines(ofKind: "SoundIsleSongPoster")
            } catch {
                if !Task.isCancelled, currentKey == key { retryAfter = .now.addingTimeInterval(60) }
            }
        }
        return key
    }

    func clear() {
        fetch?.cancel()
        currentURL = nil
        currentKey = nil
        retryAfter = nil
        initialized = true
        discardArtwork(except: nil)
    }

    private func discardArtwork(except key: String?) {
        guard let folder = WidgetArtworkFiles.directory,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        let retainedName = key.map { $0 + ".jpg" }
        for file in files where file.lastPathComponent != retainedName {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // The music service builds this public album-image URL from the album ID.
    private static func publicCoverKey(_ url: URL) -> String? {
        guard url.scheme == "https", url.host == "y.gtimg.cn", url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil,
              url.path.range(of: #"^/music/photo_new/T002R800x800M000[A-Za-z0-9]+\.jpg$"#, options: .regularExpression) != nil
        else { return nil }
        return SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @concurrent private static func downloadCover(from url: URL) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 12
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (download, response) = try await session.download(from: url)
        defer { try? FileManager.default.removeItem(at: download) }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let count = try download.resourceValues(forKeys: [.fileSizeKey]).fileSize, (1...8_000_000).contains(count),
              let source = CGImageSourceCreateWithURL(download as CFURL, nil) else { throw URLError(.badServerResponse) }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 800]
        let bytes = NSMutableData()
        guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let output = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw URLError(.cannotDecodeContentData) }
        CGImageDestinationAddImage(output, bitmap, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw URLError(.cannotDecodeContentData) }
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try (bytes as Data).write(to: temp, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return temp
    }
}
