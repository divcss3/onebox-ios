import Foundation
import OneBoxCore
import OneBoxTestSupport
import Synchronization

/// BrokenSecretStore 是一个读写都会失败的存储，用来看钥匙串出毛病时认证流程怎么办。
final class BrokenSecretStore: SecretStore {
    private let failing: Set<String>
    private let items = InMemorySecretStore()

    /// failing 是会失败的项；空集合表示全都失败。
    init(failing: Set<String> = []) { self.failing = failing }

    private func check(_ key: String) throws {
        if failing.isEmpty || failing.contains(key) { throw SecretStoreError.keychain(-25308) }
    }

    func read(_ key: String) throws -> String? {
        try check(key)
        return try items.read(key)
    }

    func write(_ value: String, for key: String) throws {
        try check(key)
        try items.write(value, for: key)
    }

    func remove(_ key: String) throws {
        try check(key)
        try items.remove(key)
    }

    func removeAll() throws {
        try check("")
        try items.removeAll()
    }
}

/// HoldingTransport 包着桩传输，把指定的请求扣在半路，直到测试放行：
/// 用来测「请求还在飞的时候又发生了别的事」，比如一批同时到的 401、请求飞行中忘记了服务器。
final class HoldingTransport: HTTPTransport {
    private struct State {
        var held: Set<String> = []
        var arrivals: [String: Int] = [:]
        var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    }

    let base: StubTransport
    private let state = Mutex(State())

    init(base: StubTransport) { self.base = base }

    /// key 是「方法 路径」，如 `GET /api/auth/me`。
    private static func key(of request: URLRequest) -> String {
        "\(request.httpMethod ?? "GET") \(request.url?.path ?? "")"
    }

    /// hold 让此后到达的这类请求都扣在半路。
    func hold(_ key: String) { state.withLock { _ = $0.held.insert(key) } }

    /// release 放行已扣住的这类请求，此后到达的也不再扣。
    func release(_ key: String) {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.held.remove(key)
            return state.waiting.removeValue(forKey: key) ?? []
        }
        for waiter in waiters { waiter.resume() }
    }

    /// arrivals 是到达过的这类请求的个数，被扣住的也算。
    func arrivals(_ key: String) -> Int { state.withLock { $0.arrivals[key, default: 0] } }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let key = Self.key(of: request)
        state.withLock { $0.arrivals[key, default: 0] += 1 }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let waits = state.withLock { state -> Bool in
                guard state.held.contains(key) else { return false }
                state.waiting[key, default: []].append(continuation)
                return true
            }
            if !waits { continuation.resume() }
        }
        return try await base.data(for: request)
    }

    func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        try await base.stream(for: request)
    }
}

/// AuthBody 是认证接口的各种响应体，测试里反复要用。
enum AuthBody {
    /// me 拼一个「已登录」的 `me` 响应数据；`isSuper` 与 `apps` 传 nil 表示服务器没有写这个字段。
    static func me(
        email: String = AuthFixture.email, canLogout: Bool = true, isSuper: Bool? = nil, apps: [String]? = nil
    ) -> JSONValue {
        var fields: [String: JSONValue] = [
            "authenticated": .bool(true), "email": .string(email), "can_logout": .bool(canLogout),
        ]
        if let isSuper { fields["super"] = .bool(isSuper) }
        if let apps { fields["apps"] = .array(apps.map { .string($0) }) }
        return .object(fields)
    }

    static func signedIn(email: String = AuthFixture.email, isSuper: Bool? = true, apps: [String]? = nil)
        -> StubOutcome
    {
        .ok(me(email: email, isSuper: isSuper, apps: apps))
    }

    static let guest: StubOutcome = .ok(["authenticated": false, "ipv6": false])

    /// gateRefused 是所有「没登录」的 401 共用的那一句。
    static let gateRefused: StubOutcome = .apiFailure(status: 401, message: Messages.gateRefused)

    /// knock 是敲门成功的响应：原样的 JSON，不套信封。
    static func knock(_ token: String) -> StubOutcome {
        .json(#"{"gate_token":"\#(token)","expires_at":4102531200}"#)
    }

    static let knockRejected: StubOutcome = .bytes(Data(), status: 404)

    static let offline: StubOutcome = .failure(URLError(.notConnectedToInternet))

    /// login 是登录成功的响应。
    static func login(
        email: String = AuthFixture.email, session: String = AuthFixture.sessionToken, isSuper: Bool? = true,
        apps: [String]? = nil
    ) -> StubOutcome {
        var fields: [String: JSONValue] = [
            "email": .string(email), "expires_at": .number(1_799_193_600), "session_token": .string(session),
        ]
        if let isSuper { fields["super"] = .bool(isSuper) }
        if let apps { fields["apps"] = .array(apps.map { .string($0) }) }
        return .ok(.object(fields))
    }
}

/// AuthHarness 把一个 `AuthStore` 与它的全部替身装在一起：桩传输、内存里的钥匙串与服务器地址、手动时钟、
/// 手动的墙上时间、日志收集器。每个测试自己造一个，互不干扰。
@MainActor
final class AuthHarness {
    static let meKey = "GET /api/auth/me"
    static let knockKey = "POST /api/gate/knock"

    let stub = StubTransport()
    let transport: HoldingTransport
    let servers = InMemoryServerAddressStore()
    let clock = ManualClock()
    let time = TestNow(AuthFixture.now)
    let log = RecordingAuthLog()
    let requestLog = RecordingRequestLog()
    let vault: CredentialVault
    let store: AuthStore

    /// init 按给的凭据先把保险箱填好，再造状态机；传 nil 的项不存。
    init(
        server: String? = AuthFixture.server, secret: String? = nil, gateToken: String? = nil,
        session: String? = nil, secrets: (any SecretStore)? = nil
    ) {
        let transport = HoldingTransport(base: stub)
        self.transport = transport
        let vault = CredentialVault(secrets: secrets ?? InMemorySecretStore(), servers: servers)
        self.vault = vault
        if let server, let address = ServerAddress(server) { vault.save(server: address) }
        if let secret, let value = GateSecret(secret) { try? vault.save(secret: value) }
        if let gateToken, let value = GateToken(gateToken) { try? vault.save(gateToken: value) }
        if let session { try? vault.save(sessionToken: session) }
        let time = time
        store = AuthStore(
            vault: vault, transport: transport, clock: clock, now: { time.date }, log: log, requestLog: requestLog)
    }

    // MARK: 桩

    func stubKnock(_ outcome: StubOutcome) { stub.stub("POST", "/api/gate/knock", outcome) }

    func stubKnockOK(_ token: String = AuthFixture.renewedGateToken) { stubKnock(AuthBody.knock(token)) }

    func stubMe(_ outcome: StubOutcome) { stub.stub("GET", "/api/auth/me", outcome) }

    // MARK: 看发生了什么

    /// sentLines 是传输层收到的全部请求，写成「方法 路径」，按先后。
    var sentLines: [String] { stub.sent.map { "\($0.method) \($0.path)" } }

    /// count 是传输层收到过几个这样的请求。
    func count(_ line: String) -> Int { sentLines.filter { $0 == line }.count }

    /// lastMe 是最近一个发给 `me` 的请求。
    var lastMe: StubTransport.SentRequest? { stub.requests("GET", "/api/auth/me").last }

    /// firstLaunch 造一个刚装好、什么也没存的状态机，并走完启动流程：停在连接界面。
    static func firstLaunch(secrets: (any SecretStore)? = nil) async -> AuthHarness {
        let harness = AuthHarness(server: nil, secrets: secrets)
        await harness.store.start()
        return harness
    }

    /// signedIn 造一个已经登录好的状态机：有口令、有效的门禁令牌、会话令牌，`me` 说是超管。
    static func signedIn() async -> AuthHarness {
        let harness = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        harness.stubMe(AuthBody.signedIn())
        await harness.store.start()
        return harness
    }
}

/// superIdentity 是测试里「超管登录了」的身份。
let superIdentity = Identity(email: AuthFixture.email, canLogout: true, isSuper: true)
