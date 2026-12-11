import Foundation
import OneBoxCore
import OneBoxTestSupport

/// AuthSample 是连接与登录界面的测试共用的假值：全是一眼看出是假的，没有任何真实的口令、令牌或邮箱。
enum AuthSample {
    static let server = "https://box.example.test"
    static let host = "box.example.test"
    static let secret = "FixtureSecret_0000000001"
    static let email = "me@example.test"
    static let code = "123456"
    static let sessionToken = "FixtureSession_0000000001"
    /// link 是一条合法的敲门链接。
    static let link = "\(server)/\(secret)"
    /// now 是测试里的「此刻」（2026-12-07 UTC 零点）。
    static let now = Date(timeIntervalSince1970: 1_796_601_600)
    /// 很久以后才到期的门禁令牌（2100 年）。
    static let gateToken = "4102444800." + String(repeating: "0", count: 64)

    static let knockOK = StubOutcome.json(#"{"gate_token":"\#(gateToken)","expires_at":4102444800}"#)
    static let knockRejected = StubOutcome.bytes(Data(), status: 404)
    static let guest = StubOutcome.ok(["authenticated": false, "ipv6": false])
    static let gateRefused = StubOutcome.apiFailure(status: 401, message: Messages.gateRefused)
    static let wrongCode = StubOutcome.apiFailure(status: 401, message: Messages.wrongCode)
    static let invalidEmail = StubOutcome.apiFailure(status: 400, message: "请输入有效的邮箱地址")

    static func signedIn(email: String = email, isSuper: Bool? = true, apps: [String]? = nil) -> JSONValue {
        var fields: [String: JSONValue] = [
            "authenticated": true, "email": .string(email), "can_logout": true, "ipv6": false,
        ]
        if let isSuper { fields["super"] = .bool(isSuper) }
        if let apps { fields["apps"] = .array(apps.map { .string($0) }) }
        return .object(fields)
    }

    static func codeSent(seconds: Int = 60) -> StubOutcome {
        .ok(["cooldown_seconds": .number(Double(seconds))])
    }

    static func loggedIn(email: String = email) -> StubOutcome {
        .ok([
            "email": .string(email), "expires_at": 4_102_444_800, "super": true,
            "session_token": .string(sessionToken),
        ])
    }
}

/// AuthModelHarness 把一个真的 `AuthStore` 与它的替身装在一起：桩传输、内存里的钥匙串与服务器地址、手动的墙上时间。
/// 界面模型的测试走真的状态机而不是替身：模型对状态机说的话（返回的文案、阶段的变化）才是它真正的依赖。
@MainActor
final class AuthModelHarness {
    let stub = StubTransport()
    let time = TestNow(AuthSample.now)
    let log = RecordingAuthLog()
    let auth: AuthStore

    /// init 按给的凭据先把保险箱填好；传 nil 的项不存。
    init(server: String? = nil, secret: String? = nil, gateToken: String? = nil, session: String? = nil) {
        let vault = CredentialVault(secrets: InMemorySecretStore(), servers: InMemoryServerAddressStore())
        if let server, let address = ServerAddress(server) { vault.save(server: address) }
        if let secret, let value = GateSecret(secret) { try? vault.save(secret: value) }
        if let gateToken, let value = GateToken(gateToken) { try? vault.save(gateToken: value) }
        if let session { try? vault.save(sessionToken: session) }
        let time = time
        auth = AuthStore(
            vault: vault, transport: stub, now: { time.date }, log: log, requestLog: NoRequestLog())
    }

    /// firstLaunch 造一个刚装好、什么也没存的状态机，走完启动流程：停在连接界面。
    static func firstLaunch() async -> AuthModelHarness {
        let harness = AuthModelHarness()
        await harness.auth.start()
        return harness
    }

    /// atLogin 造一个已经敲开门、停在登录界面的状态机。
    static func atLogin() async -> AuthModelHarness {
        let harness = AuthModelHarness(
            server: AuthSample.server, secret: AuthSample.secret, gateToken: AuthSample.gateToken)
        harness.stub.stub("GET", "/api/auth/me", AuthSample.guest)
        await harness.auth.start()
        return harness
    }

    /// sent 是传输层收到的发给 `方法 路径` 的请求。
    func sent(_ method: String, _ path: String) -> [StubTransport.SentRequest] {
        stub.requests(method, path)
    }
}
