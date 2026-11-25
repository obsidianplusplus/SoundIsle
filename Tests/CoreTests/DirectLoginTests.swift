import Foundation
import Synchronization
import Testing
@testable import SoundIsleCore

private final class QQStubProtocol: URLProtocol, @unchecked Sendable {
    struct State: Sendable {
        var smsCode = 0
        var loginCode = 0
        var loginDataCode: Int?
        var requests: [URLRequest] = []
    }
    static let state = Mutex(State())
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let snapshot = Self.state.withLock { state in state.requests.append(request); return state }
        let body = Self.body(of: request)
        let requestJSON = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let item = requestJSON["req_0"] as? [String: Any] ?? [:]
        let method = item["method"] as? String ?? ""
        var code = 0
        var data: [String: Any] = [:]
        var envelope: [String: Any]
        if request.url?.host == "api.tencentmusic.com" {
            envelope = ["data": "{\"data\":{\"q16\":\"test-q16\",\"q36\":\"test-q36\"}}"]
        } else {
            switch method {
            case "GetSession": data = ["session": ["uid": "test-uid", "sid": "test-sid"]]
            case "SendPhoneAuthCode":
                code = snapshot.smsCode
                if code == 20276 { data = ["securityURL": "https://y.qq.com/security/test"] }
            case "Login":
                code = snapshot.loginCode
                data = ["musicid": 12345, "str_musicid": "12345", "musickey": "test-only-key", "encryptUin": "test-uin", "loginType": 2,
                        "refresh_key": "test-opaque-refresh-field"]
                if let loginDataCode = snapshot.loginDataCode { data["code"] = loginDataCode }
            case "GetHomepageHeader": data = ["Info": ["BaseInfo": ["Name": "测试音乐用户", "Avatar": "https://y.gtimg.cn/test-avatar.png"]]]
            case "vip_login_base": data = ["identity": ["vip": 1]]
            case "GetPlaylistByUin": data = ["v_playlist": []]
            case "CgiGetPlaylistFavInfo": data = ["v_list": [], "hasmore": 0]
            default: break
            }
            envelope = ["code": 0, "req_0": ["code": code, "data": data]]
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
    static func body(of request: URLRequest) -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open(); defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 4096)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

@Suite(.serialized) @MainActor
struct DirectLoginTests {
    private func client(smsCode: Int = 0, loginCode: Int = 0, loginDataCode: Int? = nil) -> QQMusicClient {
        QQStubProtocol.state.withLock { $0 = .init(smsCode: smsCode, loginCode: loginCode, loginDataCode: loginDataCode) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [QQStubProtocol.self]
        return QQMusicClient(session: URLSession(configuration: configuration))
    }
    @Test func sendsSMSDirectlyToQQMusic() async throws {
        let client = client()
        let result = try await client.sendSMS(phone: "13800138000", countryCode: "86")
        #expect(result.status == "sent")
        let requests = QQStubProtocol.state.withLock { $0.requests }
        #expect(requests.allSatisfy { ["u.y.qq.com", "api.tencentmusic.com"].contains($0.url?.host ?? "") })
        let sms = try #require(requests.last)
        let payload = try #require(JSONSerialization.jsonObject(with: QQStubProtocol.body(of: sms)) as? [String: Any])
        let req = try #require(payload["req_0"] as? [String: Any])
        #expect(req["module"] as? String == "music.login.LoginServer")
        #expect(req["method"] as? String == "SendPhoneAuthCode")
        let params = try #require(req["param"] as? [String: Any])
        #expect(params["phoneNo"] as? String == "13800138000")
        #expect(params["areaCode"] as? String == "86")
        #expect(params["encryptedPhoneNo"] == nil)
    }
    @Test(arguments: [(20276, "captcha"), (100001, "rateLimited")])
    func preservesQQSafetyChallenges(_ code: Int, expected: String) async throws {
        let result = try await client(smsCode: code).sendSMS(phone: "13800138000", countryCode: "86")
        #expect(result.status == expected)
        if code == 20276 { #expect(result.captchaURL?.host == "y.qq.com") }
    }
    @Test func logsInAndKeepsOpaqueCredentialFields() async throws {
        let client = client()
        let profile = try await client.login(phone: "13800138000", code: "123456", countryCode: "86")
        #expect(profile.nickname == "测试音乐用户")
        #expect(profile.membership == "绿钻会员")
        let saved = try #require(client.exportCredential())
        let restored = QQMusicClient(credentialData: saved)
        let raw = try #require(restored.credential?.rawResponse)
        let fields = try #require(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        #expect(fields["refresh_key"] as? String == "test-opaque-refresh-field")
    }
    @Test func invalidCodeDoesNotProduceCredential() async {
        let client = client(loginCode: 20271)
        do {
            _ = try await client.login(phone: "13800138000", code: "111111", countryCode: "86")
            Issue.record("Invalid upstream SMS code was accepted")
        } catch { #expect(client.credential == nil) }
    }
    @Test func nestedLoginFailureRejectsEvenCredentialBearingResponse() async {
        let client = client(loginDataCode: 20271)
        do {
            _ = try await client.login(phone: "13800138000", code: "111111", countryCode: "86")
            Issue.record("Nested QQ login error must be rejected before accepting credential fields")
        } catch {
            #expect(error.localizedDescription.contains("验证码"))
            #expect(client.credential == nil)
            #expect(client.exportCredential() == nil)
            let requests = QQStubProtocol.state.withLock { $0.requests }
            #expect(!requests.contains { String(decoding: QQStubProtocol.body(of: $0), as: UTF8.self).contains("GetHomepageHeader") })
        }
    }
    @Test func cannotDeleteSomeoneElsesPlaylist() async {
        let data = try! JSONEncoder().encode(QQCredential(musicID: "12345", musicKey: "test-only-key", encryptUIN: "test-uin", loginType: 2, rawResponse: Data()))
        let stub = client()
        try! stub.restoreCredential(data)
        do {
            try await stub.deletePlaylist(MusicPlaylist(id: "999999", title: "其他人的歌单", isOwned: true))
            Issue.record("Account ownership must be checked against QQ, including when the UI flag claims ownership")
        } catch {
            let requests = QQStubProtocol.state.withLock { $0.requests }
            #expect(!requests.contains { String(decoding: QQStubProtocol.body(of: $0), as: UTF8.self).contains("DelPlaylist") })
        }
    }
}
