import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@Suite("AuthStore：日志里没有凭据；便捷判断")
@MainActor
struct AuthStoreLogTests {
    // 与别的测试不同的、一眼认得出来的假值：在日志里搜它们。
    private static let secret = "RedactSecret_00000000001"
    private static let gateToken = AuthFixture.makeGateToken(expiring: 4_102_444_800, fill: "7")
    private static let renewedToken = AuthFixture.makeGateToken(expiring: 4_102_531_200, fill: "8")
    private static let session = "RedactSession_000000000000001"
    private static let email = "redact.me@example.test"
    private static let code = "654321"

    /// needles 是不许在日志里出现的东西，连令牌里那一长串十六进制的部分也单独搜一遍。
    private static let needles = [
        secret, gateToken, String(repeating: "7", count: 64), renewedToken, String(repeating: "8", count: 64),
        session, email, "redact.me", code,
    ]

    @Test("从启动、敲门、要验证码、登录、被 401 重新判定、退出到忘记服务器走一遍：认证事件与请求记录里搜不到任何凭据")
    func nothingSecretIsLogged() async throws {
        #expect(GateSecret(Self.secret) != nil)
        let h = AuthHarness(secret: Self.secret, gateToken: AuthFixture.expiredGateToken)
        h.stubKnockOK(Self.gateToken)
        h.stubMe(AuthBody.guest)
        h.stub.stub("POST", "/api/auth/send-code", .ok(["cooldown_seconds": 60]))
        h.stub.stub("POST", "/api/auth/login", AuthBody.login(email: Self.email, session: Self.session))
        h.stub.stub("POST", "/api/auth/logout", .ok(.null))
        h.stub.stub("GET", "/api/things", AuthBody.gateRefused)

        await h.store.start()
        #expect(h.store.phase == .needsLogin)
        _ = await h.store.sendCode(to: Self.email)
        _ = await h.store.signIn(email: Self.email, code: Self.code)
        #expect(h.store.phase == .ready(Identity(email: Self.email, canLogout: true, isSuper: true)))

        // 运行中被 401：门禁令牌失效，换新令牌；再来一次，这回是会话失效。
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused, AuthBody.signedIn(email: Self.email))
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knock(Self.renewedToken))
        let api = try #require(h.store.api)
        let _: Empty? = try? await api.get("/things")
        h.time.advance(by: 60)
        h.stub.restub("GET", "/api/auth/me", AuthBody.guest)
        let _: Empty? = try? await api.get("/things")
        #expect(h.store.phase == .needsLogin)

        _ = await h.store.signIn(email: Self.email, code: Self.code)
        await h.store.signOut()
        h.store.forgetServer()

        // 流程确实走完了：事件不是空的，也包含各个关键步骤。
        #expect(h.log.events.count >= 12)
        for event in [AuthEvent.signedIn, .signedOut, .serverForgotten, .knockSucceeded, .codeRequested] {
            #expect(h.log.events.contains(event))
        }

        let logged = h.log.text + "\n" + String(describing: h.requestLog.entries)
        for needle in Self.needles {
            #expect(!logged.contains(needle), "日志里出现了不该出现的内容：\(needle.prefix(8))…")
        }
        // 请求记录只有方法与路径：路径里没有查询串，也没有任何一段像口令。
        #expect(h.requestLog.entries.allSatisfy { $0.path.hasPrefix("/api/") && !$0.path.contains("?") })
    }

    // MARK: 便捷判断

    private static let tools = IdentityTests.tools

    @Test("没登录（任何非 ready 的状态）时什么都用不了，也没有落点")
    func nothingWhenNotReady() async {
        let h = AuthHarness(server: nil)
        await h.store.start()
        #expect(h.store.identity == nil)
        #expect(!h.store.canUse("files"))
        #expect(h.store.entry(in: Self.tools) == nil)
    }

    @Test("超管登录：什么都能用，落点是落地应用")
    func superWhenReady() async {
        let h = await AuthHarness.signedIn()
        #expect(h.store.identity == superIdentity)
        #expect(h.store.canUse("system", superOnly: true))
        #expect(h.store.entry(in: Self.tools)?.id == "binance")
    }

    @Test("成员登录：只能用授权的；没授权落地应用时落点是第一个用得了的")
    func memberWhenReady() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn(isSuper: false, apps: ["files"]))
        await h.store.start()
        #expect(h.store.canUse("files"))
        #expect(!h.store.canUse("binance"))
        #expect(h.store.entry(in: Self.tools)?.id == "files")
    }
}
