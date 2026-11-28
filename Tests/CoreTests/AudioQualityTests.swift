import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import SoundIsleCore

private final class QualityProtocol: URLProtocol, @unchecked Sendable {
    struct State: Sendable {
        var authorized: Set<AudioQuality> = [.standard]
        var forceStandardFile = false
        var filenames: [String] = []
        var songMIDs: [String] = []
        var advertisedHosts: [String] = []
        var absoluteSource: String?
        var stallRouting = false
        var routingRequests = 0
    }
    static let state = Mutex(State())
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let payload = (try? JSONSerialization.jsonObject(with: Self.body(request))) as? [String: Any] ?? [:]
        let requestItem = payload["req_0"] as? [String: Any] ?? [:]
        let parameters = requestItem["param"] as? [String: Any] ?? [:]
        let method = requestItem["method"] as? String ?? ""
        var data: [String: Any] = [:]
        var envelope: [String: Any]
        if request.url?.host == "api.tencentmusic.com" {
            envelope = ["data": "{\"data\":{\"q16\":\"test-q16\",\"q36\":\"test-q36\"}}"]
        } else {
            switch method {
            case "GetSession": data = ["session": ["uid": "test-uid", "sid": "test-sid"]]
            case "CgiGetTrackInfo":
                data = ["tracks": [["id": 1, "mid": "test-song", "type": 0, "file": ["media_mid": "test-media"]]]]
            case "UrlGetVkey":
                let files = parameters["filename"] as? [String] ?? []
                let snapshot = Self.state.withLock { state in
                    state.filenames = files; state.songMIDs = parameters["songmid"] as? [String] ?? []
                    return state
                }
                data = ["midurlinfo": files.reversed().map { filename -> [String: Any] in
                    let allowed = AudioQuality(filename: filename).map { snapshot.authorized.contains($0) } ?? false
                    let actualFile = snapshot.forceStandardFile ? "M500test-media.mp3" : filename
                    return ["filename": filename, "result": allowed ? 0 : 104003,
                            "purl": allowed ? (snapshot.absoluteSource ?? "") + actualFile + "?vkey=test-only" : ""]
                }]
                data["sip"] = snapshot.advertisedHosts
            case "GetCdnDispatch":
                let stalls = Self.state.withLock {
                    $0.routingRequests += 1
                    return $0.stallRouting
                }
                if stalls { return }
                data = ["sip": ["https://aqqmusic.tc.qq.com/"], "cacheTime": 30]
            default: break
            }
            envelope = ["code": 0, "req_0": ["code": 0, "data": data]]
        }
        do {
            let bytes = try JSONSerialization.data(withJSONObject: envelope)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: bytes)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() { }
    private static func body(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open(); defer { stream.close() }
        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            bytes.append(contentsOf: buffer.prefix(count))
        }
        return bytes
    }
}

@Suite(.serialized) @MainActor
struct AudioQualityTests {
    private let track = Track(id: "test-song", title: "Example", artist: "Example", album: "Example", duration: 240)

    private func client(authorized: Set<AudioQuality>, decodable: Set<AudioQuality> = [], forceStandardFile: Bool = false) throws -> QQMusicClient {
        QualityProtocol.state.withLock { $0 = .init(authorized: authorized, forceStandardFile: forceStandardFile) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [QualityProtocol.self]
        let credential = QQCredential(musicID: "12345", musicKey: "test-only", encryptUIN: "test-uin", loginType: 2, rawResponse: Data())
        return QQMusicClient(credentialData: try JSONEncoder().encode(credential), session: URLSession(configuration: configuration),
                             inspectAudioTrack: { quality, _ in decodable.contains(quality) })
    }

    @Test func requestsUpstreamOrdinaryFormatsAndUsesMediaMID() async throws {
        let response = try await client(authorized: Set(AudioQuality.allCases)).stream(track: track, quality: .master)
        let snapshot = QualityProtocol.state.withLock { $0 }
        #expect(snapshot.filenames == ["C200test-media.m4a", "C400test-media.m4a", "M500test-media.mp3",
                                       "C600test-media.m4a", "M800test-media.mp3", "F000test-media.flac",
                                       "Q000test-media.flac", "AI00test-media.flac", "Q001test-media.flac",
                                       "Q003test-media.ogg", "D004test-media.mp4", "DT03test-media.mp4"])
        #expect(snapshot.songMIDs == Array(repeating: "test-song", count: 12))
        #expect(response.resolvedQuality == .master)
        #expect(response.availableQualities == AudioQuality.allCases.filter { !$0.requiresInspection })
        #expect(Set(response.sourcesToInspect?.map(\.key) ?? []) == [.surround51, .surround71, .dolbyAtmos, .dtsX])
        #expect(response.url.path == "/AI00test-media.flac")
        #expect(response.qualityNotice == nil)
    }

    @Test func authorizationRoutingSkipsSupplementaryDispatch() async throws {
        let client = try client(authorized: [.standard])
        QualityProtocol.state.withLock {
            $0.advertisedHosts = ["https://aqqmusic.tc.qq.com/audio/"]
            $0.stallRouting = true
        }
        let response = try await client.stream(track: track)
        #expect(response.url.absoluteString == "https://aqqmusic.tc.qq.com/audio/M500test-media.mp3?vkey=test-only")
        #expect(QualityProtocol.state.withLock { $0.routingRequests } == 0)
    }

    @Test func directAuthorizedMediaURLDoesNotWaitForRouting() async throws {
        let client = try client(authorized: [.standard])
        QualityProtocol.state.withLock {
            $0.absoluteSource = "https://amobile.music.tc.qq.com/selected/"
            $0.stallRouting = true
        }
        let response = try await client.stream(track: track)
        #expect(response.url.absoluteString == "https://amobile.music.tc.qq.com/selected/M500test-media.mp3?vkey=test-only")
        #expect(QualityProtocol.state.withLock { $0.routingRequests } == 0)
    }

    @Test func stalledRoutingFallsBackToTheAuthorizedPath() async throws {
        let client = try client(authorized: [.standard])
        QualityProtocol.state.withLock {
            $0.stallRouting = true
            $0.advertisedHosts = ["https://outside.example/"]
        }
        let clock = ContinuousClock()
        let start = clock.now
        let response = try await client.stream(track: track)
        #expect(clock.now - start < .seconds(6))
        #expect(QualityProtocol.state.withLock { $0.routingRequests } == 1)
        #expect(response.url.absoluteString == "https://isure.stream.qqmusic.qq.com/M500test-media.mp3?vkey=test-only")
    }

    @Test func reusesRoutesAcrossSongsAndClearsThemWhenCredentialsChange() async throws {
        let client = try client(authorized: [.standard])
        _ = try await client.stream(track: track)
        let second = Track(id: "second-song", title: "Second", artist: "Example", album: "Example", duration: 180)
        let response = try await client.stream(track: second)
        #expect(response.url.host == "aqqmusic.tc.qq.com")
        let request = QualityProtocol.state.withLock { $0 }
        #expect(request.routingRequests == 1)
        #expect(request.songMIDs == Array(repeating: second.id, count: AudioQuality.allCases.count))

        let credential = QQCredential(musicID: "45678", musicKey: "fixture-new", encryptUIN: "fixture", loginType: 2, rawResponse: Data())
        try client.restoreCredential(JSONEncoder().encode(credential))
        _ = try await client.stream(track: track)
        #expect(QualityProtocol.state.withLock { $0.routingRequests } == 2)
    }

    @Test func deniedLosslessFallsBackToAuthorizedHighFile() async throws {
        let response = try await client(authorized: [.standard, .high]).stream(track: track, quality: .lossless)
        #expect(response.requestedQuality == .lossless)
        #expect(response.resolvedQuality == .high)
        #expect(response.availableQualities == [.standard, .high])
        #expect(response.quality == AudioQuality.high.streamLabel)
        #expect(response.url.path == "/M800test-media.mp3")
        #expect(response.qualityNotice != nil)
    }

    @Test func standardPreferenceDoesNotSilentlyUseBiggerFile() async throws {
        let response = try await client(authorized: Set(AudioQuality.allCases)).stream(track: track)
        #expect(response.requestedQuality == .standard)
        #expect(response.resolvedQuality == .standard)
        #expect(response.url.path == "/M500test-media.mp3")
    }

    @Test func deniedMasterFallsBackToAuthorizedPremiumFile() async throws {
        let response = try await client(authorized: [.standard, .lossless, .premium]).stream(track: track, quality: .master)
        #expect(response.requestedQuality == .master)
        #expect(response.resolvedQuality == .premium)
        #expect(response.availableQualities == [.standard, .lossless, .premium])
        #expect(response.url.path == "/Q000test-media.flac")
        #expect(response.quality == AudioQuality.premium.streamLabel)
        #expect(response.qualityNotice != nil)
    }

    @Test func authorizedAACIsTheLastFallback() async throws {
        let response = try await client(authorized: [.dataSaver]).stream(track: track, quality: .master)
        #expect(response.resolvedQuality == .dataSaver)
        #expect(response.availableQualities == [.dataSaver])
        #expect(response.url.path == "/C400test-media.m4a")
    }

    @Test func returnedStandardFileCannotMasqueradeAsLossless() async throws {
        let response = try await client(authorized: Set(AudioQuality.allCases), forceStandardFile: true).stream(track: track, quality: .lossless)
        #expect(response.resolvedQuality == .standard)
        #expect(response.availableQualities == [.standard])
        #expect(response.quality == AudioQuality.standard.streamLabel)
    }

    @Test func preferredSpatialTrackRequiresSystemDecoder() async throws {
        let client = try client(authorized: [.high, .dolbyAtmos, .dtsX], decodable: [.dolbyAtmos])
        let dolby = try await client.stream(track: track, quality: .dolbyAtmos)
        #expect(dolby.resolvedQuality == .dolbyAtmos)
        #expect(dolby.availableQualities == [.high, .dolbyAtmos])
        let dts = try await client.stream(track: track, quality: .dtsX)
        #expect(dts.resolvedQuality == .high)
        #expect(dts.availableQualities == [.high])
        #expect(dts.sourcesToInspect?[.dtsX] == nil)
        let dolbyURLs = try #require(dts.sourcesToInspect?[.dolbyAtmos])
        #expect(await client.playableSpatialSource(for: .dolbyAtmos, urls: dolbyURLs) != nil)
    }

    @Test func spatialOnlySongCanStartWhenFormatIsPlayable() async throws {
        let client = try client(authorized: [.surround51], decodable: [.surround51])
        let response = try await client.stream(track: track)
        #expect(response.resolvedQuality == .surround51)
        #expect(response.availableQualities == [.surround51])
    }

    @Test func stereoFallbackCodecDoesNotMatchSpatialLabel() async throws {
        #expect(!AudioQuality.dtsX.matchesSpatialTrack(codec: "aac ", channels: 2))
        #expect(!AudioQuality.dolbyAtmos.matchesSpatialTrack(codec: "aac ", channels: 2))
        #expect(!AudioQuality.surround51.matchesSpatialTrack(codec: "flac", channels: 2))
        #expect(AudioQuality.surround51.matchesSpatialTrack(codec: "flac", channels: 6))
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let wav = root.appendingPathComponent("App/Resources/Tide.wav")
        #expect(try await !QQMusicClient.inspectSpatialTrack(.dtsX, url: wav))
    }

    @Test func nativeMultichannelFLACIsRecognized() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".flac")
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            let output = try AVAudioFile(forWriting: file, settings: [
                AVFormatIDKey: kAudioFormatFLAC, AVNumberOfChannelsKey: 6, AVSampleRateKey: 48_000
            ])
            let silence = try #require(AVAudioPCMBuffer(pcmFormat: output.processingFormat, frameCapacity: 48000))
            silence.frameLength = silence.frameCapacity
            try output.write(from: silence)
            output.close()
        }
        #expect(try await QQMusicClient.inspectSpatialTrack(.surround51, url: file))
        #expect(try await !QQMusicClient.inspectSpatialTrack(.dolbyAtmos, url: file))
    }

    @Test func deniedFilesRemainUnavailable() async throws {
        do {
            _ = try await client(authorized: []).stream(track: track, quality: .lossless)
            Issue.record("An unauthorized track produced a playable source")
        } catch { #expect(error is MusicError) }
    }

    @Test func missingMediaMIDUsesDoubledSongMID() {
        #expect(AudioQuality.lossless.filename(songMID: "song-mid", mediaMID: "") == "F000song-midsong-mid.flac")
        #expect(AudioQuality(filename: "RS02sample.mp3") == nil)
        #expect(AudioQuality(filename: "F0M0sample.mflac") == nil)
        #expect(AudioQuality(filename: "D0M4sample.mmp4") == nil)
        #expect(AudioQuality(filename: "DTM3sample.mmp4") == nil)
    }
}
