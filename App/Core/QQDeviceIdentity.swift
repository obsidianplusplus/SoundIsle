// Native port of QQMusicApi 0.9.0 QIMEI request format (GPL-3.0-or-later).
// The Android-shaped protocol identity is generated locally. It is not the device's hardware identity.
import Foundation
import Security
import CommonCrypto
import CryptoKit

@MainActor
final class QQDeviceIdentity {
    let androidID: String
    let openUDID: String
    let openUDID2: String
    let imei: String
    let model = "24129PN74C"
    let brand = "Xiaomi"
    let fingerprint = "Xiaomi/dada/dada:16/BP2A.250605.031.A3/OS3.0.260511.1.WOCCNXM.STABLE-OS31:user/release-keys"
    let oaid = ""
    let osVersion = "16"
    private var inflight: Task<(q16: String, q36: String), any Error>?

    init(defaults: UserDefaults = .standard) {
        func identity(_ key: String, length: Int) -> String {
            if let existing = defaults.string(forKey: key), existing.count == length { return existing }
            let generated = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(length))
            defaults.set(generated, forKey: key); return generated
        }
        androidID = identity("qq.protocol.androidID", length: 16)
        openUDID = identity("qq.protocol.openUDID", length: 32)
        openUDID2 = identity("qq.protocol.openUDID2", length: 32)
        if let existing = defaults.string(forKey: "qq.protocol.imei") { imei = existing }
        else {
            var digits = (0..<14).map { _ in Int.random(in: 0...9) }
            let sum = digits.enumerated().reduce(0) { partial, pair in
                let value = pair.offset % 2 == 1 ? pair.element * 2 : pair.element
                return partial + (value > 9 ? value - 9 : value)
            }
            digits.append((10 - sum % 10) % 10)
            let value = digits.map(String.init).joined()
            defaults.set(value, forKey: "qq.protocol.imei"); imei = value
        }
    }

    func qimei(using session: URLSession) async throws -> (q16: String, q36: String) {
        let defaults = UserDefaults.standard
        if let q16 = defaults.string(forKey: "qq.qimei.q16"), let q36 = defaults.string(forKey: "qq.qimei.q36"),
           !q16.isEmpty, !q36.isEmpty, Date().timeIntervalSince1970 - defaults.double(forKey: "qq.qimei.saved") < 86_400 {
            return (q16, q36)
        }
        if let inflight { return try await inflight.value }
        let task = Task { @MainActor in try await self.requestQimei(using: session) }
        inflight = task
        defer { inflight = nil }
        let result = try await task.value
        defaults.set(result.q16, forKey: "qq.qimei.q16")
        defaults.set(result.q36, forKey: "qq.qimei.q36")
        defaults.set(Date().timeIntervalSince1970, forKey: "qq.qimei.saved")
        return result
    }

    private func requestQimei(using session: URLSession) async throws -> (q16: String, q36: String) {
        let version = "20.9.0.8"
        let appKey = "0AND0HD6FE4HY80F"
        let extra = "{\"appKey\":\"\(appKey)\"}"
        let reserved: [String: Any] = [
            "harmony": "0", "clone": "0", "containe": "", "kelong": "0", "multiUser": "0", "pre": "0",
            "oz": try QQDeviceCrypto.aes(key: Data("lvcwmSYVr2Axv1gn".utf8), content: Data(androidID.utf8), iv: Data("Zs0ntDqG2jyhKN0c".utf8)).base64EncodedString(),
            "oo": try QQDeviceCrypto.aes(key: Data("lvcwmSYVr2Axv1gn".utf8), content: Data(model.utf8), iv: Data("Zs0ntDqG2jyhKN0c".utf8)).base64EncodedString(),
            "ip": privateAddress, "uptimes": Self.utcFormatter.string(from: Date().addingTimeInterval(-Double(Int.random(in: 0...14400)))),
            "bod": "sun", "brd": brand, "dv": "dada", "firstLevel": "35", "manufact": brand,
            "name": "dada", "host": "", "kernel": "", "av": version, "ch": ""
        ]
        let payload: [String: Any] = [
            "androidId": androidID, "platformId": 1, "appKey": appKey, "appVersion": version,
            "beaconIdSrc": beaconID(), "brand": brand, "channelId": "10003505", "cid": "", "imei": imei,
            "imsi": "", "mac": "", "model": model, "networkType": "wifi", "oaid": "",
            "osVersion": "Android 16,level 36", "qimei": "", "qimei36": "", "sdkVersion": "1.2.13.6",
            "targetSdkVersion": "30", "audit": "", "userId": "{}", "packageId": "com.tencent.qqmusic",
            "deviceType": "Phone", "sdkName": "", "reserved": String(decoding: try JSONSerialization.data(withJSONObject: reserved, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
        ]
        let key = Self.randomHex()
        let nonce = Self.randomHex()
        let timestamp = Int(Date().timeIntervalSince1970)
        let encryptedKey = try QQDeviceCrypto.rsa(Data(key.utf8)).base64EncodedString()
        let encryptedPayload = try QQDeviceCrypto.aes(key: Data(key.utf8), content: JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .withoutEscapingSlashes])).base64EncodedString()
        let sign = QQDeviceCrypto.md5(encryptedKey + encryptedPayload + String(timestamp * 1000) + nonce + "ZdJqM15EeO2zWc08" + extra)
        let body: [String: Any] = ["app": 0, "os": 1, "qimeiParams": ["key": encryptedKey, "params": encryptedPayload,
            "time": String(timestamp), "nonce": nonce, "sign": sign, "extra": extra]]
        var request = URLRequest(url: URL(string: "https://api.tencentmusic.com/tme/trpc/proxy")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("GetQimei", forHTTPHeaderField: "method")
        request.setValue("trpc.tme_datasvr.qimeiproxy.QimeiProxy", forHTTPHeaderField: "service")
        request.setValue("qimei_qq_android", forHTTPHeaderField: "appid")
        request.setValue(QQDeviceCrypto.md5("qimei_qq_androidpzAuCmaFAaFaHrdakPjLIEqKrGnSOOvH" + String(timestamp)), forHTTPHeaderField: "sign")
        request.setValue("QQMusic", forHTTPHeaderField: "User-Agent")
        request.setValue(String(timestamp), forHTTPHeaderField: "timestamp")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let outer = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nested = outer["data"] as? String,
              let inner = try JSONSerialization.jsonObject(with: Data(nested.utf8)) as? [String: Any],
              let result = inner["data"] as? [String: Any],
              let q16 = result["q16"] as? String, !q16.isEmpty,
              let q36 = result["q36"] as? String, !q36.isEmpty else {
            throw MusicError.message("QQ 音乐设备验证暂时不可用，请稍后重试。")
        }
        return (q16, q36)
    }
    private var privateAddress: String {
        let hash = QQDeviceCrypto.md5(androidID)
        let first = Int(hash.prefix(2), radix: 16) ?? 0
        let next = Int(hash.dropFirst(2).prefix(2), radix: 16) ?? 0
        return "192.168.\(first).\(next % 253 + 2)"
    }
    private func beaconID() -> String {
        let stamp = Self.monthFormatter.string(from: .now) + "01"
        let random1 = Int.random(in: 100000...999999), random2 = Int.random(in: 100000000...999999999)
        let dated: Set<Int> = [1, 2, 13, 14, 17, 18, 21, 22, 25, 26, 29, 30, 33, 34, 37, 38]
        return (1...40).map { index in
            if dated.contains(index) { return "k\(index):\(stamp)\(random1).\(random2);" }
            if index == 3 { return "k3:0000000000000000;" }
            if index == 4 { return "k4:\(Self.randomHex());" }
            return "k\(index):\(Int.random(in: 0...9999));"
        }.joined()
    }
    private static func randomHex() -> String { (0..<16).map { _ in String("0123456789abcdef".randomElement()!) }.joined() }
    private static let utcFormatter: DateFormatter = {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0); formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"; return formatter
    }()
    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0); formatter.dateFormat = "yyyy-MM-"; return formatter
    }()
}

enum QQDeviceCrypto {
    static func md5(_ value: String) -> String {
        Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func aes(key: Data, content: Data, iv: Data? = nil) throws -> Data {
        let vector = iv ?? key
        guard key.count == 16, vector.count == 16 else { throw MusicError.message("设备验证加密参数无效。") }
        let capacity = content.count + kCCBlockSizeAES128
        var output = [UInt8](repeating: 0, count: capacity)
        var count = 0
        let status = key.withUnsafeBytes { keyBytes in
            vector.withUnsafeBytes { ivBytes in
                content.withUnsafeBytes { input in
                    CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                        keyBytes.baseAddress, key.count, ivBytes.baseAddress, input.baseAddress, content.count,
                        &output, capacity, &count)
                }
            }
        }
        guard status == kCCSuccess else { throw MusicError.message("设备验证加密失败。") }
        return Data(output.prefix(count))
    }
    static func rsa(_ content: Data) throws -> Data {
        let base64 = "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDEIxgwoutfwoJxcGQeedgP7FG9qaIuS0qzfR8gWkrkTZKM2iWHn2ajQpBRZjMSoSf6+KJGvar2ORhBfpDXyVtZCKpqLQ+FLkpncClKVIrBwv6PHyUvuCb0rIarmgDnzkfQAqVufEtR64iazGDKatvJ9y6B9NMbHddGSAUmRTCrHQIDAQAB"
        guard let spki = Data(base64Encoded: base64) else { throw MusicError.message("设备验证公钥无效。") }
        // X.509 SubjectPublicKeyInfo has a 22-byte prefix for this fixed 1024-bit RSA key.
        let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic, kSecAttrKeySizeInBits as String: 1024]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(Data(spki.dropFirst(22)) as CFData, attributes as CFDictionary, &error),
              let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, content as CFData, &error) else {
            throw MusicError.message("无法建立 QQ 音乐设备验证请求。")
        }
        return encrypted as Data
    }
}
