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
                            "purl": allowed ? actualFile + "?vkey=test-only" : ""]
                }]
            case "GetCdnDispatch": data = ["sip": ["https://aqqmusic.tc.qq.com/"]]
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

    private func client(authorized: Set<AudioQuality>, forceStandardFile: Bool = false) throws -> QQMusicClient {
        QualityProtocol.state.withLock { $0 = .init(authorized: authorized, forceStandardFile: forceStandardFile) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [QualityProtocol.self]
        let credential = QQCredential(musicID: "12345", musicKey: "test-only", encryptUIN: "test-uin", loginType: 2, rawResponse: Data())
        return QQMusicClient(credentialData: try JSONEncoder().encode(credential), session: URLSession(configuration: configuration))
    }

    @Test func requestsUpstreamOrdinaryFormatsAndUsesMediaMID() async throws {
        let response = try await client(authorized: Set(AudioQuality.allCases)).stream(track: track, quality: .master)
        let snapshot = QualityProtocol.state.withLock { $0 }
        #expect(snapshot.filenames == ["C400test-media.m4a", "M500test-media.mp3", "M800test-media.mp3", "F000test-media.flac", "Q000test-media.flac", "AI00test-media.flac"])
        #expect(snapshot.songMIDs == Array(repeating: "test-song", count: 6))
        #expect(response.resolvedQuality == .master)
        #expect(response.availableQualities == AudioQuality.allCases)
        #expect(response.url.path == "/AI00test-media.flac")
        #expect(response.qualityNotice == nil)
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
        #expect(AudioQuality(filename: "Q001sample.flac") == nil)
        #expect(AudioQuality(filename: "D004sample.mp4") == nil)
    }
}
