import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@Suite("CredentialVault：把钥匙串与服务器地址包成认证要用的几项")
struct CredentialVaultTests {
    private let server = ServerAddress(AuthFixture.server)!
    private let secret = GateSecret(AuthFixture.secret)!
    private let gate = GateToken(AuthFixture.gateToken)!

    private func makeVault(
        secrets: any SecretStore = InMemorySecretStore(), servers: any ServerAddressStore = InMemoryServerAddressStore()
    ) -> CredentialVault {
        CredentialVault(secrets: secrets, servers: servers)
    }

    @Test("什么都没存过：快照是空的")
    func empty() {
        let snapshot = makeVault().load()
        #expect(snapshot.server == nil)
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.sessionToken == nil)
        #expect(snapshot.failedReads == 0)
    }

    @Test("存下的四项原样读回")
    func roundTrip() throws {
        let vault = makeVault()
        vault.save(server: server)
        try vault.save(secret: secret)
        try vault.save(gateToken: gate)
        try vault.save(sessionToken: AuthFixture.sessionToken)

        let snapshot = vault.load()
        #expect(snapshot.server == server)
        #expect(snapshot.secret == secret)
        #expect(snapshot.gateToken == gate)
        #expect(snapshot.gateToken?.expiresAt == gate.expiresAt)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
    }

    @Test("机密按约定的名字放进钥匙串，服务器地址不在其中：它不是机密")
    func storageLayout() throws {
        let secrets = InMemorySecretStore()
        let servers = InMemoryServerAddressStore()
        let vault = makeVault(secrets: secrets, servers: servers)
        vault.save(server: server)
        try vault.save(secret: secret)
        try vault.save(gateToken: gate)
        try vault.save(sessionToken: AuthFixture.sessionToken)

        #expect(try secrets.read("gate_secret") == AuthFixture.secret)
        #expect(try secrets.read("gate_token") == AuthFixture.gateToken)
        #expect(try secrets.read("session_token") == AuthFixture.sessionToken)
        #expect(servers.read() == server)
        for key in ["server", "server_address", "gate_token_expires_at"] {
            #expect(try secrets.read(key) == nil)
        }
    }

    @Test("覆盖：新值替换旧值")
    func overwrite() throws {
        let vault = makeVault()
        try vault.save(sessionToken: AuthFixture.sessionToken)
        try vault.save(sessionToken: AuthFixture.otherSessionToken)
        try vault.save(gateToken: gate)
        try vault.save(gateToken: GateToken(AuthFixture.renewedGateToken)!)
        let snapshot = vault.load()
        #expect(snapshot.sessionToken == AuthFixture.otherSessionToken)
        #expect(snapshot.gateToken?.revealed == AuthFixture.renewedGateToken)
    }

    @Test("退出只清会话令牌：口令、门禁令牌与服务器都留着")
    func clearSession() throws {
        let vault = makeVault()
        vault.save(server: server)
        try vault.save(secret: secret)
        try vault.save(gateToken: gate)
        try vault.save(sessionToken: AuthFixture.sessionToken)
        try vault.clearSession()

        let snapshot = vault.load()
        #expect(snapshot.sessionToken == nil)
        #expect(snapshot.server == server)
        #expect(snapshot.secret == secret)
        #expect(snapshot.gateToken == gate)
    }

    @Test("口令被服务器拒绝：清掉口令与门禁令牌，服务器地址与会话令牌不动")
    func clearGate() throws {
        let vault = makeVault()
        vault.save(server: server)
        try vault.save(secret: secret)
        try vault.save(gateToken: gate)
        try vault.save(sessionToken: AuthFixture.sessionToken)
        try vault.clearGate()

        let snapshot = vault.load()
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.server == server)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
    }

    @Test("忘记服务器：全部清空，包括服务器地址")
    func clearAll() throws {
        let vault = makeVault()
        vault.save(server: server)
        try vault.save(secret: secret)
        try vault.save(gateToken: gate)
        try vault.save(sessionToken: AuthFixture.sessionToken)
        try vault.clearAll()

        let snapshot = vault.load()
        #expect(snapshot.server == nil)
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.sessionToken == nil)
    }

    @Test("清空一个本来就是空的保险箱不是错")
    func clearingEmptyIsFine() throws {
        let vault = makeVault()
        try vault.clearSession()
        try vault.clearGate()
        try vault.clearAll()
    }

    @Test("钥匙串里被写坏的东西当作没有：形状不对的口令与令牌，不算读取失败")
    func garbageIsAbsent() {
        let secrets = InMemorySecretStore([
            "gate_secret": "太短", "gate_token": "不是令牌", "session_token": AuthFixture.sessionToken,
        ])
        let snapshot = makeVault(secrets: secrets).load()
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
        #expect(snapshot.failedReads == 0)
    }

    @Test("读钥匙串失败：那一项当作没有，其余照读，失败的项数记在快照里")
    func failedReads() throws {
        let broken = BrokenSecretStore(failing: ["gate_token"])
        let servers = InMemoryServerAddressStore()
        servers.write(server)
        let snapshot = makeVault(secrets: broken, servers: servers).load()
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.server == server)
        #expect(snapshot.failedReads == 1)

        let allBroken = makeVault(secrets: BrokenSecretStore()).load()
        #expect(allBroken.failedReads == 3)
    }

    @Test("写钥匙串失败：抛出来，让调用方决定怎么办")
    func failedWrites() {
        let vault = makeVault(secrets: BrokenSecretStore())
        #expect(throws: SecretStoreError.self) { try vault.save(secret: secret) }
        #expect(throws: SecretStoreError.self) { try vault.save(gateToken: gate) }
        #expect(throws: SecretStoreError.self) { try vault.save(sessionToken: AuthFixture.sessionToken) }
        #expect(throws: SecretStoreError.self) { try vault.clearAll() }
    }
}

@Suite("ServerAddressStore：服务器地址放在 UserDefaults 里")
struct ServerAddressStoreTests {
    @Test("内存版：写、读、删")
    func inMemory() {
        let store = InMemoryServerAddressStore()
        #expect(store.read() == nil)
        let address = ServerAddress(AuthFixture.server)!
        store.write(address)
        #expect(store.read() == address)
        store.write(nil)
        #expect(store.read() == nil)
    }

    @Test("真实的 UserDefaults：写、读、删，用独一无二的套件名，用完清掉")
    func userDefaults() {
        let suite = "dev.onebox.tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = UserDefaultsServerAddressStore(suiteName: suite)
        #expect(store.read() == nil)

        let address = ServerAddress("http://192.0.2.7:18080")!
        store.write(address)
        #expect(store.read() == address)
        // 另开一个实例读，证明确实落了盘而不是留在对象里。
        #expect(UserDefaultsServerAddressStore(suiteName: suite).read() == address)

        store.write(nil)
        #expect(store.read() == nil)
    }

    @Test("UserDefaults 里被写成了看不懂的东西：当作没有")
    func userDefaultsGarbage() {
        let suite = "dev.onebox.tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        UserDefaults(suiteName: suite)?.set("ftp://不是地址", forKey: UserDefaultsServerAddressStore.defaultKey)
        #expect(UserDefaultsServerAddressStore(suiteName: suite).read() == nil)
    }
}
