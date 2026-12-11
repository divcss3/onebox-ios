import OneBoxCore
import Testing

@testable import ToolWeizhang

/// 蓝牙口令只存在钥匙串（测试里是内存）：和登录用的凭据分开放，退出登录时不会被一起清掉。
struct BlePasscodeStoreTests {
    @Test("没有记过：读出来是空串")
    func emptyByDefault() {
        #expect(BlePasscodeStore(secrets: InMemorySecretStore()).read().isEmpty)
    }

    @Test("记下后读得出来；两端的空白去掉；再记一次就覆盖")
    func writeThenRead() throws {
        let secrets = InMemorySecretStore()
        let store = BlePasscodeStore(secrets: secrets)
        try store.write("  fixture-ble-token \n")
        #expect(store.read() == "fixture-ble-token")
        try store.write("another-token")
        #expect(store.read() == "another-token")
    }

    @Test("写空串等于忘掉：存储里不留一个空值；清除之后读出来是空串")
    func emptyValueForgets() throws {
        let secrets = InMemorySecretStore()
        let store = BlePasscodeStore(secrets: secrets)
        try store.write("fixture-ble-token")
        try store.write("   ")
        #expect(store.read().isEmpty)
        #expect(try secrets.read(BlePasscodeStore.key) == nil)
        try store.write("fixture-ble-token")
        try store.clear()
        #expect(store.read().isEmpty)
    }

    @Test("存的位置固定：同一份存储里别的项不受影响")
    func leavesOtherItemsAlone() throws {
        let secrets = InMemorySecretStore(["session.token": "FixtureToken_not_real"])
        let store = BlePasscodeStore(secrets: secrets)
        try store.write("fixture-ble-token")
        try store.clear()
        #expect(try secrets.read("session.token") == "FixtureToken_not_real")
    }

    @Test("读不出来（钥匙串出错）当作没有，让用户重新输入一次")
    func unreadableIsTreatedAsEmpty() {
        struct Broken: SecretStore {
            func read(_ key: String) throws -> String? { throw SecretStoreError.corrupted }
            func write(_ value: String, for key: String) throws {}
            func remove(_ key: String) throws {}
            func removeAll() throws {}
        }
        #expect(BlePasscodeStore(secrets: Broken()).read().isEmpty)
    }
}
