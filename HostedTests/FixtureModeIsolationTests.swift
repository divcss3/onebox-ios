import Foundation
import OneBoxCore
import Security
import Testing

@testable import OneBox

/// 夹具模式不碰真实的钥匙串与 `UserDefaults`：只读地拍下 App 自己那个服务名下所有条目的账号与修改时间，
/// 再把一整轮夹具流程（敲门、要验证码、登录、退出、忘记服务器）走完，两次快照必须一样。
/// 快照只读属性、不读口令本身，所以对模拟器里可能存着的真实凭据没有副作用。
@Suite("夹具模式与真实存储", .serialized)
@MainActor
struct FixtureModeIsolationTests {
    /// snapshot 是一个服务名下所有条目的「账号 | 创建时间 | 修改时间」，按文字排序。
    /// 钥匙串报「没有条目」是正常的空；别的错误（比如没有访问组）要当场失败，不能被当成空而让比较白白通过。
    private func snapshot(service: String) throws -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try #require(status == errSecSuccess, "钥匙串查询失败：\(status)")
        let items = try #require(result as? [[String: Any]])
        return items.map { item in
            let account = item[kSecAttrAccount as String] as? String ?? ""
            let created = (item[kSecAttrCreationDate as String] as? Date)?.timeIntervalSince1970 ?? 0
            let modified = (item[kSecAttrModificationDate as String] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(account)|\(created)|\(modified)"
        }.sorted()
    }

    private func identity(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func addProbe(service: String, account: String, value: String) {
        var attributes = identity(service: service, account: account)
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #expect(SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess)
    }

    private func removeProbe(service: String, account: String) {
        SecItemDelete(identity(service: service, account: account) as CFDictionary)
    }

    @Test("对照：快照看得见一条条目的新增、改写与删除，所以「没变」才说明了点什么")
    func theSnapshotSeesAdditionsUpdatesAndRemovals() throws {
        let service = "dev.onebox.tests.\(UUID().uuidString.lowercased())"
        let account = "isolation-probe"
        defer { removeProbe(service: service, account: account) }

        let empty = try snapshot(service: service)
        addProbe(service: service, account: account, value: "FixtureProbe_0000000001")
        let added = try snapshot(service: service)
        #expect(added != empty, "新增一条，快照应当变")

        // 修改时间的精度是秒；隔开一秒多，改写才一定留下痕迹。
        Thread.sleep(forTimeInterval: 1.1)
        let update = [kSecValueData as String: Data("FixtureProbe_0000000002".utf8)]
        #expect(
            SecItemUpdate(identity(service: service, account: account) as CFDictionary, update as CFDictionary)
                == errSecSuccess)
        #expect(try snapshot(service: service) != added, "改写一条，快照应当变")

        removeProbe(service: service, account: account)
        #expect(try snapshot(service: service) == empty, "删掉之后，快照应当回到空")
    }

    @Test("整轮夹具流程走完：App 自己那组钥匙串条目与 UserDefaults 里的服务器地址一点没变")
    func aFullFixtureRunLeavesTheRealStoresAlone() async throws {
        let service = KeychainSecretStore().service
        // 在 App 自己的服务名下放一条探针：夹具流程万一对这个服务名整组清除或写入，快照会变；
        // 探针的账号是独一无二的，不会碰到真实的口令与令牌，测试结束就删掉。
        let probe = "isolation-probe-\(UUID().uuidString.lowercased())"
        addProbe(service: service, account: probe, value: "FixtureProbe_0000000001")
        defer { removeProbe(service: service, account: probe) }
        let keychainBefore = try snapshot(service: service)
        #expect(keychainBefore.contains { $0.hasPrefix(probe) }, "探针要在快照里，否则这次比较什么也说明不了")
        let addressBefore = UserDefaults.standard.string(forKey: UserDefaultsServerAddressStore.defaultKey)

        // 夹具模式的开关放在一个独一无二的临时套件里，不动 App 真正的 UserDefaults。
        let suite = "dev.onebox.hostedtests.\(UUID().uuidString.lowercased())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "OneBoxFixtureMode")

        // 每一步之后都比一次：真实钥匙串若被用上，口令与令牌在登录之后才会存在，走完退出再比就看不出来了。
        func expectUntouched(after step: String) throws {
            #expect(try snapshot(service: service) == keychainBefore, "夹具流程在「\(step)」之后动了真实的钥匙串")
            #expect(
                UserDefaults.standard.string(forKey: UserDefaultsServerAddressStore.defaultKey) == addressBefore,
                "夹具流程在「\(step)」之后动了真实的 UserDefaults")
        }

        let auth = Launch.make(defaults: defaults).auth
        await auth.start()
        #expect(auth.phase == .needsKnock(.initial))
        try expectUntouched(after: "启动")

        #expect(await auth.connect(to: FixtureLaunch.server, secret: FixtureLaunch.secret) == nil)
        #expect(auth.phase == .needsLogin)
        try expectUntouched(after: "敲门")

        #expect(await auth.sendCode(to: "me@example.test") == nil)
        #expect(await auth.signIn(email: "me@example.test", code: "123456") == nil)
        #expect(auth.identity?.isSuper == true, "流程要真的走到登录成功，否则「没碰」只是因为什么都没做")
        try expectUntouched(after: "登录")

        await auth.signOut()
        try expectUntouched(after: "退出登录")

        auth.forgetServer()
        #expect(auth.phase == .needsKnock(.initial))
        try expectUntouched(after: "忘记服务器")
    }
}
