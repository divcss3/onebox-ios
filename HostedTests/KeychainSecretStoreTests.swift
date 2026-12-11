import Foundation
import OneBoxCore
import Security
import Testing

/// 钥匙串的真实读写：每个测试一个独一无二的服务名，用完整组清掉，不碰别的数据。
@Suite("KeychainSecretStore（真实钥匙串）", .serialized)
struct KeychainSecretStoreTests {
    /// withStore 给测试一个独一无二服务名的钥匙串存储，无论测试成败，结束时都把这一组清掉。
    private func withStore(_ body: (KeychainSecretStore, String) throws -> Void) throws {
        let service = "dev.onebox.tests.\(UUID().uuidString.lowercased())"
        let store = KeychainSecretStore(service: service)
        defer { try? store.removeAll() }
        try body(store, service)
    }

    private func attributes(service: String, key: String) -> [String: Any]? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? [String: Any]
    }

    @Test("满足机密存储的契约")
    func satisfiesTheContract() throws {
        try withStore { store, _ in try checkSecretStoreContract(store) }
    }

    @Test("不同服务名的两组互不相干，清掉一组不影响另一组")
    func servicesAreIsolatedFromEachOther() throws {
        try withStore { first, _ in
            try withStore { second, _ in
                try first.write("FixtureSecret_0000000001", for: "gate_secret")
                try second.write("FixtureSecret_0000000002", for: "gate_secret")

                try first.removeAll()

                #expect(try first.read("gate_secret") == nil)
                #expect(try second.read("gate_secret") == "FixtureSecret_0000000002")
            }
        }
    }

    @Test("存进去的条目：只在首次解锁之后可读，且不同步 iCloud")
    func storesWithDeviceOnlyAccessibility() throws {
        try withStore { store, service in
            try store.write("FixtureSecret_0000000001", for: "gate_secret")

            let stored = attributes(service: service, key: "gate_secret")
            #expect(
                stored?[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                    as String)
            #expect((stored?[kSecAttrSynchronizable as String] as? Bool) != true)
        }
    }

    @Test("覆盖一条旧条目时，把宽松的可访问性纠正回来")
    func updatingReassertsTheAccessibility() throws {
        try withStore { store, service in
            let loose: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: "gate_secret",
                kSecValueData as String: Data("FixtureSecret_0000000001".utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
            ]
            #expect(SecItemAdd(loose as CFDictionary, nil) == errSecSuccess)

            try store.write("FixtureSecret_0000000002", for: "gate_secret")

            let stored = attributes(service: service, key: "gate_secret")
            #expect(
                stored?[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                    as String)
            #expect(try store.read("gate_secret") == "FixtureSecret_0000000002")
        }
    }

    @Test("读到不是合法文本的内容：按「已损坏」失败，错误里不带任何内容")
    func unreadableContentIsReportedAsCorrupted() throws {
        try withStore { store, service in
            let broken: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: "gate_secret",
                kSecValueData as String: Data([0xFF, 0xFE, 0xFD]),
            ]
            #expect(SecItemAdd(broken as CFDictionary, nil) == errSecSuccess)

            #expect(throws: SecretStoreError.corrupted) { _ = try store.read("gate_secret") }
        }
    }

    @Test("默认的服务名是「<bundle id>.credentials」")
    func theDefaultServiceNameFollowsTheBundleIdentifier() {
        let expected = (Bundle.main.bundleIdentifier ?? "dev.onebox.app") + ".credentials"

        #expect(KeychainSecretStore().service == expected)
    }
}
