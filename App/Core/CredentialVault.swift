import Foundation
import Security

struct CredentialVault {
    private let service: String
    private let account: String
    init(service: String = "app.soundisle.qqmusic.native", account: String = "credential-v1") {
        self.service = service; self.account = account
    }
    func read() -> Data? {
        var query = attributes
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
    func save(_ data: Data) throws {
        let status = SecItemUpdate(attributes as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw failure(status) }
        var query = attributes
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(query as CFDictionary, nil)
        guard added == errSecSuccess else { throw failure(added) }
    }
    func delete() { SecItemDelete(attributes as CFDictionary) }
    private var attributes: [String: Any] { [kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service, kSecAttrAccount as String: account] }
    private func failure(_ status: OSStatus) -> MusicError {
        if status == errSecMissingEntitlement {
            return .message("当前安装包无法访问系统钥匙串，请使用正确签名的版本重新安装。")
        }
        if status == errSecInteractionNotAllowed { return .message("暂时无法访问系统钥匙串，请解锁设备后重试。") }
        return .message("无法保存登录状态，请稍后重试。")
    }
#if DEBUG
    /// Exercises the actual signed app's keychain entitlement without touching an account credential.
    static func verifyTestRecord() throws {
        let test = CredentialVault(service: "app.soundisle.keychain.diagnostic", account: UUID().uuidString)
        defer { test.delete() }
        let first = Data("non-sensitive-keychain-probe".utf8)
        let updated = Data("updated-non-sensitive-keychain-probe".utf8)
        try test.save(first)
        guard test.read() == first else { throw MusicError.message("钥匙串写入检查失败。") }
        try test.save(updated)
        guard test.read() == updated else { throw MusicError.message("钥匙串更新检查失败。") }
        test.delete()
        guard test.read() == nil else { throw MusicError.message("钥匙串清除检查失败。") }
    }
#endif
}
