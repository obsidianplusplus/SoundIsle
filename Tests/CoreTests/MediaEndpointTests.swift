import Foundation
import Testing
@testable import SoundIsleCore

struct MediaEndpointTests {
    @Test func prefersExplicitHTTPSDNSAndPreservesAuthorizationQuery() {
        let path = "M500example.mp3?vkey=test%2Btoken%2Fpart&guid=123&fromtag=3"
        let roots = [
            "http://119.188.133.125/amobile.music.tc.qq.com/",
            "http://ws.stream.qqmusic.qq.com/",
            "https://aqqmusic.tc.qq.com/",
            "https://sjy6.stream.qqmusic.qq.com/"
        ]
        let urls = QQMediaEndpoint.candidates(path: path, roots: roots)
        #expect(urls.first?.host == "aqqmusic.tc.qq.com")
        #expect(urls.dropFirst().first?.host == "sjy6.stream.qqmusic.qq.com")
        #expect(!urls.contains { $0.host == "119.188.133.125" })
        #expect(urls.allSatisfy { $0.scheme == "https" })
        #expect(urls.allSatisfy { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.percentEncodedQuery == "vkey=test%2Btoken%2Fpart&guid=123&fromtag=3" })
        #expect(urls.contains { $0.host == "amobile.music.tc.qq.com" && $0.path == "/M500example.mp3" })
    }

    @Test func stripsEmbeddedVirtualHostFromAbsoluteIPURL() {
        let urls = QQMediaEndpoint.candidates(
            path: "http://119.188.133.125/amobile.music.tc.qq.com/M500example.mp3?vkey=test-only",
            roots: ["https://aqqmusic.tc.qq.com/"])
        #expect(urls.first?.absoluteString == "https://aqqmusic.tc.qq.com/M500example.mp3?vkey=test-only")
        #expect(urls.contains { $0.absoluteString == "https://amobile.music.tc.qq.com/M500example.mp3?vkey=test-only" })
        #expect(!urls.contains { $0.absoluteString.contains("119.188.133.125") })
    }

    @Test func keepsOrdinaryBasePathAndDeduplicates() {
        let urls = QQMediaEndpoint.candidates(path: "song.mp3?x=1", roots: [
            "https://ws.stream.qqmusic.qq.com/audio/",
            "https://ws.stream.qqmusic.qq.com/audio/"
        ])
        #expect(urls.first?.path == "/audio/song.mp3")
        #expect(urls.filter { $0.host == "ws.stream.qqmusic.qq.com" }.count == 1)
    }

    @Test func preservesVirtualHostPathUnderValidDNSAuthority() {
        let urls = QQMediaEndpoint.candidates(path: "song.mp3?vkey=test-only", roots: [
            "https://aqqmusic.tc.qq.com/amobile.music.tc.qq.com/"
        ])
        #expect(urls.first?.absoluteString == "https://aqqmusic.tc.qq.com/amobile.music.tc.qq.com/song.mp3?vkey=test-only")
    }

    @Test func rejectsUntrustedAuthoritiesInsteadOfWeakeningTLS() {
        let urls = QQMediaEndpoint.candidates(path: "song.mp3?vkey=test-only", roots: [
            "https://203.0.113.1/", "https://[2001:db8::1]/", "https://music-file.y.qq.com/",
            "https://aqqmusic.tc.qq.com.attacker.test/", "https://example.test/",
            "https://user:password@aqqmusic.tc.qq.com/", "https://aqqmusic.tc.qq.com:444/"
        ])
        #expect(urls.map(\.host) == ["isure.stream.qqmusic.qq.com"])
    }

    @Test func existingStreamPayloadStillDecodesWithoutAlternatives() throws {
        let response = try JSONDecoder().decode(StreamResponse.self,
            from: Data(#"{"url":"https://aqqmusic.tc.qq.com/test.mp3","quality":"MP3"}"#.utf8))
        #expect(response.urls == nil)
    }
}
