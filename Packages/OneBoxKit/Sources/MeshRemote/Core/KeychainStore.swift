import Foundation
import Security

/// Minimal Keychain wrapper for storing server passwords.
enum KeychainStore {
    /// 服务名挂在 OneBox 的 bundle id 下，与独立版 MeshRemote 的条目分开。
    private static let service = "\(Bundle.main.bundleIdentifier ?? "dev.onebox.app").meshremote.credentials"

    private static let lock = NSLock()
    private static var memory: [String: String] = [:]

    /// OneBox 夹具模式只碰内存，绝不读写真实钥匙串。
    private static var usesMemory: Bool { UserDefaults.standard.bool(forKey: "OneBoxFixtureMode") }

    static func setPassword(_ password: String, account: String) {
        if usesMemory {
            lock.withLock { memory[account] = password }
            return
        }
        let data = Data(password.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    static func password(account: String) -> String? {
        if usesMemory { return lock.withLock { memory[account] } }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func deletePassword(account: String) {
        if usesMemory {
            lock.withLock { _ = memory.removeValue(forKey: account) }
            return
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
