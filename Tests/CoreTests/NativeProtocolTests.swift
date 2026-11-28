import Foundation
import Testing
@testable import SoundIsleCore

struct QQRequestSignerTests {
    // Expected values were computed with the upstream Python zzc_sign function.
    @Test(arguments: [
        ("", "zzcf0e03e5gx4qeiq5cfgdyqwu7sdqfsb5fro3aa45053"),
        ("{}", "zzcf8e26805gyafigxmxjehoe02mvsjjgtwzw6f1a05f9"),
        (#"{"歌单":"我的喜欢"}"#, "zzcbb0e0aflqnjnpqvbk2yw3vgcrozan0xlgg0ff5f32a")
    ])
    func matchesPythonSignatureVector(_ vector: (String, String)) {
        #expect(QQRequestSigner.zzc(Data(vector.0.utf8)) == vector.1)
    }

    @Test func signatureUsesExactSerializedBytes() {
        let first = QQRequestSigner.zzc(Data(#"{"query":"test"}"#.utf8))
        let second = QQRequestSigner.zzc(Data(#"{ "query": "test" }"#.utf8))
        #expect(first != second)
    }

    @Test(arguments: [("", 5_381), ("test-key", 2_094_044_315), ("abcdef0123456789", 1_121_800_967), ("你好🎵", 216_389_399)])
    func matchesPythonGTKVector(_ vector: (String, Int)) {
        #expect(QQRequestSigner.gtk(vector.0) == vector.1)
    }

    @Test func qrcTapUsesFirstSungWordAndFileOffset() throws {
        let source = "[offset: +350]\n[5000,4000] (5050,200)你(5800,300)好(6150,500)"
        let line = try #require(QQRequestSigner.parseLyrics(source).first)
        #expect(line.time == 4.65)
        #expect(line.seekTime == 5.45)
        #expect(line.cues?.last?.start == 5.8)
    }

    @Test func lrcOffsetAppliesOnceForBothParserEntryPoints() throws {
        for (source, expected) in [("[offset:-850]\n[00:03.65]A", 4.5),
                                   ("[00:03.65]A\n[OFFSET:650]", 3.0),
                                   ("[offset:1600]\n[00:01]A", 0.0)] {
            let lrc = try #require(QQRequestSigner.parseLRC(source).first)
            let mixed = try #require(QQRequestSigner.parseLyrics(source).first)
            #expect(lrc.time == expected && mixed.seekTime == expected)
        }
    }

    @Test func parsesRepeatedTimestampsAndSortsLyrics() {
        let source = "[ar:艺术家]\n[00:18.50]第二行\n[00:02.25][00:08.75]第一行\n[00:30.00]\n未计时文本"
        let lines = QQRequestSigner.parseLRC(source)
        #expect(lines.map(\.time) == [2.25, 8.75, 18.5])
        #expect(lines.map(\.text) == ["第一行", "第一行", "第二行"])
    }

    @Test func readsWordTimingsFromQRCXMLAndPreservesEscapedLyrics() throws {
        let source = """
        <QrcInfos><LyricInfo><Lyric_1 LyricContent="[ti:Example]
        [1207,2000]微(1207,300)光(2000,350)&amp;风(2400,807)
        [4000,800]再见(4030,500)！"/></LyricInfo></QrcInfos>
        """
        let lines = QQRequestSigner.parseLyrics(source)
        #expect(lines.map(\.time) == [1.207, 4.0])
        #expect(lines.map(\.text) == ["微光&风", "再见！"])
        let first = try #require(lines.first)
        #expect(first.highlight(at: 1.2, endingAt: 4) == LyricHighlight())
        let early = first.highlight(at: 1.3, endingAt: 4)
        #expect(early.completed == 0)
        #expect(abs(try #require(early.currentProgress) - 0.31) < 0.001)
        #expect(first.highlight(at: 1.9, endingAt: 4) == LyricHighlight(completed: 1))
        let late = first.highlight(at: 2.81, endingAt: 4)
        #expect(late.completed == 3)
        #expect(abs(try #require(late.currentProgress) - 0.016) < 0.001)
        #expect(first.highlight(at: 3.3, endingAt: 4) == LyricHighlight(completed: 4))
        let translated = QQRequestSigner.parseLyrics("[00:01.21]First\n[00:08.0]Unrelated")
        let merged = QQRequestSigner.addingTranslations(translated, to: lines)
        #expect(merged.map(\.translation) == ["First", nil])
        #expect(merged.first?.cues?.count == 3)
    }

    @Test func interpolatesWholeGraphemesAndSeeksBackwardWithLineOnlyLyrics() throws {
        let line = try #require(QQRequestSigner.parseLyrics("[00:10.00]你👩🏽‍🎤é好").first)
        #expect(line.cues == nil)
        #expect(line.text.count == 4)
        #expect(line.highlight(at: 14.0, endingAt: 14) == LyricHighlight(completed: 4))
        let backward = line.highlight(at: 11.1, endingAt: 14)
        #expect(backward.completed == 1)
        #expect(abs(try #require(backward.currentProgress) - 0.1) < 0.001)
        #expect(line.highlight(at: 9.9, endingAt: 14) == LyricHighlight())
    }

    @Test func overlappingWordDurationsHandOffAtNextOnset() throws {
        let line = try #require(QQRequestSigner.parseLyrics("[1000,500]a(1000,500)b(1100,100)").first)
        let overlap = line.highlight(at: 1.15, endingAt: 1.5)
        #expect(overlap.completed == 1)
        #expect(abs(try #require(overlap.currentProgress) - 0.5) < 0.001)
    }

    @Test func locatesActiveLyricAfterSeekingAcrossBoundaries() {
        let lines = QQRequestSigner.parseLyrics("[00:02]一\n[00:05]二\n[00:06]三")
        #expect(LyricLine.activeIndex(in: [], at: 0) == nil)
        #expect(LyricLine.activeIndex(in: lines, at: 0) == nil)
        #expect(LyricLine.activeIndex(in: lines, at: 5) == 1)
        #expect(LyricLine.activeIndex(in: lines, at: 20) == 2)
        #expect(LyricLine.activeIndex(in: lines, at: 4.9) == 0)
    }

    @Test func decodesPlainAndBase64Lyrics() throws {
        let source = "[00:01.25]第一行\n[00:08.00]第二行"
        #expect(try QQRequestSigner.decodeLyric(source) == source)
        #expect(try QQRequestSigner.decodeLyric(Data(source.utf8).base64EncodedString()) == source)
    }

    @Test func decodesUpstreamQRCVector() throws {
        // Generated by upstream tripledes.py ENCRYPT, then independently checked
        // with its DECRYPT and zlib.decompress. QQ's key schedule is nonstandard.
        let encrypted = "32dabb4c5e9846fa81159636c72cf51faa2f92527b4b6639654ad0e5f6f2a7cde58624090debae1f7589df8de3f46727"
        #expect(try QQRequestSigner.decodeLyric(encrypted) == "[00:01.25]第一行\n[00:08.00]第二行")
    }
}

struct QQDeviceCryptoTests {
    // Expected digests and AES-CBC ciphertext were independently generated with
    // Python hashlib and cryptography's AES / PKCS7 implementations.
    @Test(arguments: [
        ("", "d41d8cd98f00b204e9800998ecf8427e"),
        ("hello QQ Music", "0a5934ffd6b5fac9935536c13f8f6435"),
        ("手机号直连登录", "dff3b429433405087e9e2dbdd438fd31")
    ])
    func matchesPythonMD5Vector(_ vector: (String, String)) {
        #expect(QQDeviceCrypto.md5(vector.0) == vector.1)
    }

    @Test func matchesPythonAESDefaultIVVector() throws {
        let data = try QQDeviceCrypto.aes(key: Data("0123456789abcdef".utf8), content: Data("hello QQ Music".utf8))
        #expect(data.hex == "35e7a6608c6ab22553cf36de1a2eae58")
    }

    @Test func matchesPythonAESExplicitIVVector() throws {
        let data = try QQDeviceCrypto.aes(key: Data("0123456789abcdef".utf8), content: Data("手机号直连登录".utf8), iv: Data("fedcba9876543210".utf8))
        #expect(data.hex == "c81a5d20245732e7dfb397136505580d961d236653cdf7ee2d9b865ac5238bbb")
    }

    @Test func refusesInvalidAESParameters() {
        #expect(throws: (any Error).self) { try QQDeviceCrypto.aes(key: Data("short".utf8), content: Data()) }
        #expect(throws: (any Error).self) { try QQDeviceCrypto.aes(key: Data("0123456789abcdef".utf8), content: Data(), iv: Data()) }
    }

    @Test func encryptsWithQIMEIPublicKey() throws {
        let first = try QQDeviceCrypto.rsa(Data("0123456789abcdef".utf8))
        let second = try QQDeviceCrypto.rsa(Data("0123456789abcdef".utf8))
        #expect(first.count == 128)
        #expect(second.count == 128)
        #expect(first != second)
    }
}

struct CaptchaURLPolicyTests {
    @Test(arguments: [
        "https://qq.com", "https://y.qq.com/security/check", "https://ssl.ptlogin2.qq.com:443/check",
        "https://tencent.com", "https://captcha.tencent.com/verify"
    ])
    func allowsOfficialHTTPSPages(_ source: String) throws {
        #expect(QQWebPolicy.allows(try #require(URL(string: source))))
    }

    @Test(arguments: [
        "http://y.qq.com/security/check", "https://evil.example/check", "https://qq.com.evil.example",
        "https://fake-qq.com", "https://user:secret@y.qq.com", "https://y.qq.com:444/check",
        "javascript:alert(1)", "file:///tmp/captcha.html"
    ])
    func rejectsUntrustedNavigation(_ source: String) throws {
        #expect(!QQWebPolicy.allows(try #require(URL(string: source))))
    }
}

private extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
