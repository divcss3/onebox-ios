import Foundation
import Security

/// KeychainSecretStore 把机密存进系统钥匙串，一项一条「通用密码」。
///
/// 可访问性是 `AfterFirstUnlockThisDeviceOnly`：开机解锁一次之后后台也读得到（静默重新敲门用），
/// 同时不同步 iCloud、也不进换机还原的备份：机密只属于这一台设备。
public struct KeychainSecretStore: SecretStore {
    /// service 是这个 App 的这一组机密的名字，钥匙串里的条目按它归类，也只能按它整组清掉。
    public let service: String

    /// init 的 `service` 默认是 `<bundle id>.credentials`；测试里用独一无二的名字，才不会碰到真实数据。
    public init(service: String = (Bundle.main.bundleIdentifier ?? "dev.onebox.app") + ".credentials") {
        self.service = service
    }

    public func read(_ key: String) throws -> String? {
        var query = identity(of: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let text = String(data: data, encoding: .utf8) else {
                throw SecretStoreError.corrupted
            }
            return text
        case errSecItemNotFound:
            return nil
        default:
            throw SecretStoreError.keychain(status)
        }
    }

    public func write(_ value: String, for key: String) throws {
        if value.isEmpty { return try remove(key) }
        let data = Data(value.utf8)
        // 先更新、没有再新增：比先删后加少一个「删了却没加上」的瞬间。更新时也重申可访问性，纠正旧版本留下的宽松设置。
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updated = SecItemUpdate(identity(of: key) as CFDictionary, update as CFDictionary)
        switch updated {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var attributes = identity(of: key)
            attributes.merge(update) { _, new in new }
            let added = SecItemAdd(attributes as CFDictionary, nil)
            guard added == errSecSuccess else { throw SecretStoreError.keychain(added) }
        default:
            throw SecretStoreError.keychain(updated)
        }
    }

    public func remove(_ key: String) throws {
        let status = SecItemDelete(identity(of: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SecretStoreError.keychain(status) }
    }

    public func removeAll() throws {
        let status = SecItemDelete(scope as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SecretStoreError.keychain(status) }
    }

    /// scope 圈出这一组机密：通用密码、这个服务名。
    private var scope: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
    }

    /// identity 圈出其中的一项。
    private func identity(of key: String) -> [String: Any] {
        var query = scope
        query[kSecAttrAccount as String] = key
        return query
    }
}
