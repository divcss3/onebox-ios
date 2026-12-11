import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

/// 登录界面：要验证码、用验证码登录、退出；还有连接界面上的两个操作：连接新服务器、忘记服务器。
@Suite("AuthStore：登录、退出与连接")
@MainActor
struct AuthStoreSignInTests {
    private static let sendCodeKey = "POST /api/auth/send-code"
    private static let loginKey = "POST /api/auth/login"
    private static let logoutKey = "POST /api/auth/logout"

    /// guestHarness 造一个停在登录界面的状态机：门禁令牌有效，me 说没登录。
    private func guestHarness() async -> AuthHarness {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()
        #expect(h.store.phase == .needsLogin)
        return h
    }

    // MARK: 要验证码

    @Test("要验证码：发出去的邮箱去掉首尾空白，成功后按服务器给的秒数开始冷却，冷却中再点不发请求，过了才放行")
    func sendCodeCooldown() async throws {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/send-code", .ok(["cooldown_seconds": 60]))

        #expect(await h.store.sendCode(to: "  Me@Example.Test ") == nil)
        #expect(h.stub.requests("POST", "/api/auth/send-code").first?.bodyText == #"{"email":"Me@Example.Test"}"#)
        #expect(h.store.cooldown.remaining(for: "me@example.test", at: h.time.date) == 60)
        #expect(h.log.events.contains(.codeRequested))

        h.time.advance(by: 10)
        #expect(await h.store.sendCode(to: "me@example.test") == nil)
        #expect(h.count(Self.sendCodeKey) == 1)

        h.time.advance(by: 51)
        #expect(await h.store.sendCode(to: "me@example.test") == nil)
        #expect(h.count(Self.sendCodeKey) == 2)
    }

    @Test("要验证码：没填邮箱时直接提示，不发请求")
    func sendCodeEmptyEmail() async {
        let h = await guestHarness()
        #expect(await h.store.sendCode(to: "   ") == LoginRules.emailRequired)
        #expect(h.count(Self.sendCodeKey) == 0)
    }

    @Test("要验证码：服务器说邮箱格式不对，原话交回，不开始冷却")
    func sendCodeInvalidEmail() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/send-code", .apiFailure(status: 400, message: "请输入有效的邮箱地址"))
        #expect(await h.store.sendCode(to: "不是邮箱") == "请输入有效的邮箱地址")
        #expect(!h.store.cooldown.asked(for: "不是邮箱"))
    }

    @Test("要验证码：断网时说网络失败，不开始冷却")
    func sendCodeOffline() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/send-code", AuthBody.offline)
        #expect(await h.store.sendCode(to: AuthFixture.email) == Messages.networkFailure)
        #expect(!h.store.cooldown.asked(for: AuthFixture.email))
    }

    @Test("要验证码时门禁令牌已失效（401「请先登录」）：重新判定一次，并把这句话交回")
    func sendCodeGateRefused() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/send-code", AuthBody.gateRefused)
        let before = h.count(AuthHarness.meKey)

        #expect(await h.store.sendCode(to: AuthFixture.email) == Messages.gateRefused)
        #expect(h.count(AuthHarness.meKey) == before + 1)
        #expect(h.store.phase == .needsLogin)
    }

    // MARK: 登录

    @Test("登录成功：验证码只留数字、邮箱去空白；存下会话令牌，进入 ready；之后的请求带着它")
    func signInSucceeds() async throws {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/login", AuthBody.login())

        #expect(await h.store.signIn(email: " me@example.test ", code: "12 34-56") == nil)

        #expect(h.store.phase == .ready(superIdentity))
        #expect(
            h.stub.requests("POST", "/api/auth/login").first?.bodyText
                == #"{"code":"123456","email":"me@example.test"}"#)
        #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
        #expect(h.log.events.contains(.signedIn))

        h.stub.stub("GET", "/api/things", .ok(.null))
        let api = h.store.api!
        let _: Empty = try await api.get("/things")
        #expect(
            h.stub.requests("GET", "/api/things").first?.header("Authorization") == "Bearer \(AuthFixture.sessionToken)"
        )
    }

    @Test("成员登录：身份带着被授权的应用")
    func signInAsMember() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/login", AuthBody.login(isSuper: false, apps: ["files"]))
        #expect(await h.store.signIn(email: AuthFixture.email, code: AuthFixture.code) == nil)
        #expect(
            h.store.phase
                == .ready(Identity(email: AuthFixture.email, canLogout: true, isSuper: false, apps: ["files"])))
    }

    @Test("验证码不对：交回服务器那一句，留在登录界面，什么也不存")
    func signInWrongCode() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/login", .apiFailure(status: 401, message: Messages.wrongCode))

        #expect(await h.store.signIn(email: AuthFixture.email, code: "000000") == Messages.wrongCode)
        #expect(h.store.phase == .needsLogin)
        #expect(h.vault.load().sessionToken == nil)
        // 这句 401 不是「没登录」，不该引发重新判定。
        #expect(h.count(AuthHarness.meKey) == 1)
    }

    @Test("登录：邮箱或验证码没填（验证码里全是非数字也算没填），直接提示，不发请求")
    func signInMissingFields() async {
        let h = await guestHarness()
        #expect(await h.store.signIn(email: "", code: AuthFixture.code) == LoginRules.emailRequired)
        #expect(await h.store.signIn(email: AuthFixture.email, code: "") == LoginRules.codeRequired)
        #expect(await h.store.signIn(email: AuthFixture.email, code: "abc- ") == LoginRules.codeRequired)
        #expect(h.count(Self.loginKey) == 0)
    }

    @Test("登录时断网或服务器出错：说原因，留在登录界面")
    func signInFailures() async {
        let cases: [(StubOutcome, String)] = [
            (AuthBody.offline, Messages.networkFailure),
            (
                .text("<html>bad gateway</html>", status: 502, contentType: "text/html"),
                Messages.serviceUnavailable(status: 502)
            ),
        ]
        for (outcome, message) in cases {
            let h = await guestHarness()
            h.stub.stub("POST", "/api/auth/login", outcome)
            #expect(await h.store.signIn(email: AuthFixture.email, code: AuthFixture.code) == message)
            #expect(h.store.phase == .needsLogin)
        }
    }

    @Test("登录响应里没有会话令牌：App 拿它没用，当作失败，什么也不存")
    func signInWithoutSessionToken() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/login", .ok(["email": .string(AuthFixture.email), "super": true]))

        #expect(await h.store.signIn(email: AuthFixture.email, code: AuthFixture.code) == Messages.unrecognisedResponse)
        #expect(h.store.phase == .needsLogin)
        #expect(h.vault.load().sessionToken == nil)
    }

    @Test("登录时门禁令牌已失效：重新判定一次，并把「请先登录」交回")
    func signInGateRefused() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/login", AuthBody.gateRefused)
        let before = h.count(AuthHarness.meKey)

        #expect(await h.store.signIn(email: AuthFixture.email, code: AuthFixture.code) == Messages.gateRefused)
        #expect(h.count(AuthHarness.meKey) == before + 1)
    }

    // MARK: 退出

    @Test("退出登录：让服务器收掉会话，只清会话令牌，去登录界面；口令与门禁令牌留着")
    func signOut() async {
        let h = await AuthHarness.signedIn()
        h.stub.stub("POST", "/api/auth/logout", .ok(.null))

        await h.store.signOut()

        #expect(h.store.phase == .needsLogin)
        #expect(
            h.stub.requests("POST", "/api/auth/logout").first?.header("Authorization")
                == "Bearer \(AuthFixture.sessionToken)")
        let snapshot = h.vault.load()
        #expect(snapshot.sessionToken == nil)
        #expect(snapshot.secret?.revealed == AuthFixture.secret)
        #expect(snapshot.gateToken?.revealed == AuthFixture.gateToken)
        #expect(h.log.events.contains(.signedOut))
        // 退出之后发出去的请求不再带会话令牌。
        h.stub.stub("GET", "/api/things", .ok(.null))
        let api = h.store.api!
        let _: Empty? = try? await api.get("/things")
        #expect(h.stub.requests("GET", "/api/things").first?.header("Authorization") == nil)
    }

    @Test("退出时服务器没回应（断网、门禁挡下）：照样清掉本机的会话令牌，去登录界面")
    func signOutEvenWhenTheRequestFails() async {
        for outcome in [AuthBody.offline, AuthBody.gateRefused] {
            let h = await AuthHarness.signedIn()
            h.stub.stub("POST", "/api/auth/logout", outcome)
            await h.store.signOut()
            #expect(h.store.phase == .needsLogin)
            #expect(h.vault.load().sessionToken == nil)
        }
    }

    // MARK: 忘记服务器

    @Test("忘记服务器：清空全部凭据与服务器地址，回到连接界面，一个请求也不发")
    func forgetServer() async {
        let h = await AuthHarness.signedIn()
        let before = h.stub.sent.count

        h.store.forgetServer()

        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.store.server == nil)
        #expect(h.store.api == nil)
        let snapshot = h.vault.load()
        #expect(snapshot.server == nil)
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.sessionToken == nil)
        #expect(h.stub.sent.count == before)
        #expect(h.log.events.contains(.serverForgotten))
    }

    @Test("请求还在飞的时候忘记了服务器：晚到的结果不能把状态与凭据改回去")
    func lateResultAfterForgetting() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn())
        h.transport.hold(AuthHarness.meKey)
        let launching = Task { await h.store.start() }
        #expect(await eventually { h.transport.arrivals(AuthHarness.meKey) == 1 })

        h.store.forgetServer()
        h.transport.release(AuthHarness.meKey)
        await launching.value

        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.vault.load().sessionToken == nil)
        #expect(h.store.server == nil)
    }

    @Test("忘记服务器也清掉验证码的冷却：换一台服务器不该还在等")
    func forgettingClearsCooldown() async {
        let h = await guestHarness()
        h.stub.stub("POST", "/api/auth/send-code", .ok(["cooldown_seconds": 60]))
        _ = await h.store.sendCode(to: AuthFixture.email)
        #expect(h.store.cooldown.isWaiting(for: AuthFixture.email, at: h.time.date))

        h.store.forgetServer()
        #expect(!h.store.cooldown.asked(for: AuthFixture.email))
    }

    // MARK: 连接

    private func link(_ origin: String = AuthFixture.server, secret: String = AuthFixture.secret) throws -> KnockLink {
        try KnockLink.parse(AuthFixture.link(origin, secret: secret))
    }

    @Test("连接新服务器：先敲门，成功后存下服务器、口令与令牌，再问 me；敲门请求不带任何凭据")
    func connectSucceeds() async throws {
        let h = await AuthHarness.firstLaunch()
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)

        #expect(await h.store.connect(link: try link()) == nil)

        #expect(h.store.phase == .needsLogin)
        #expect(h.store.server?.host == AuthFixture.host)
        #expect(h.sentLines == [AuthHarness.knockKey, AuthHarness.meKey])
        #expect(h.stub.requests("POST", "/api/gate/knock").first?.header("X-Gate-Token") == nil)
        let snapshot = h.vault.load()
        #expect(snapshot.server?.host == AuthFixture.host)
        #expect(snapshot.secret?.revealed == AuthFixture.secret)
        #expect(snapshot.gateToken?.revealed == AuthFixture.gateToken)
    }

    @Test("重新连接同一台服务器：会话令牌留着，me 认得出来就直接进入 ready")
    func reconnectKeepsSession() async throws {
        let h = AuthHarness(session: AuthFixture.sessionToken)
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.signedIn())

        #expect(await h.store.connect(link: try link()) == nil)

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.lastMe?.header("Authorization") == "Bearer \(AuthFixture.sessionToken)")
    }

    @Test("连接另一台服务器：旧服务器的会话令牌作废，请求落在新服务器上")
    func connectToAnotherServerDropsSession() async throws {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn())
        await h.store.start()
        h.stubKnockOK(AuthFixture.otherGateToken)
        h.stub.restub("GET", "/api/auth/me", AuthBody.guest)

        let other = try link("https://other.example.test", secret: AuthFixture.otherSecret)
        #expect(await h.store.connect(link: other) == nil)

        #expect(h.store.phase == .needsLogin)
        #expect(h.store.server?.host == "other.example.test")
        #expect(h.lastMe?.header("Authorization") == nil)
        #expect(h.lastMe?.url?.host == "other.example.test")
        let snapshot = h.vault.load()
        #expect(snapshot.server?.host == "other.example.test")
        #expect(snapshot.sessionToken == nil)
        #expect(snapshot.secret?.revealed == AuthFixture.otherSecret)
    }

    @Test("连接被拒绝（404）：交回「口令不对或已更换」，状态与已有的凭据都不动，新地址也不存")
    func connectRejected() async throws {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()
        h.stubKnock(AuthBody.knockRejected)

        let other = try link("https://other.example.test", secret: AuthFixture.otherSecret)
        #expect(await h.store.connect(link: other) == AuthMessages.knockRejected)

        #expect(h.store.phase == .needsLogin)
        #expect(h.store.server?.host == AuthFixture.host)
        #expect(h.vault.load().server?.host == AuthFixture.host)
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
    }

    @Test("连接被限流或断网：交回原因，状态不动")
    func connectFailures() async throws {
        let cases: [(StubOutcome, String)] = [
            (.apiFailure(status: 429, message: Messages.tooManyRequests), Messages.tooManyRequests),
            (AuthBody.offline, Messages.networkFailure),
        ]
        for (outcome, message) in cases {
            let h = await AuthHarness.firstLaunch()
            h.stubKnock(outcome)
            #expect(await h.store.connect(link: try link()) == message)
            #expect(h.store.phase == .needsKnock(.initial))
            #expect(h.vault.load().secret == nil)
        }
    }

    @Test("敲成了门但钥匙串写不进去：不往下走，说没保存成功，什么也不改")
    func connectWhenKeychainWriteFails() async throws {
        let h = await AuthHarness.firstLaunch(secrets: BrokenSecretStore())
        h.stubKnockOK(AuthFixture.gateToken)

        #expect(await h.store.connect(link: try link()) == AuthMessages.credentialsNotSaved)
        #expect(h.store.server == nil)
        #expect(h.vault.load().server == nil)
        #expect(h.count(AuthHarness.meKey) == 0)
        #expect(h.log.events.contains(.vaultWriteFailed(.gateSecret)))
    }

    @Test("敲成了门、me 却连不上：凭据已经存下，状态是连不上，可以重试")
    func connectThenOffline() async throws {
        let h = await AuthHarness.firstLaunch()
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.offline)

        #expect(await h.store.connect(link: try link()) == nil)
        #expect(h.store.phase == .unreachable(Messages.networkFailure))
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
        #expect(h.vault.load().gateToken?.revealed == AuthFixture.gateToken)

        h.stub.restub("GET", "/api/auth/me", AuthBody.guest)
        await h.store.retry()
        #expect(h.store.phase == .needsLogin)
    }

    @Test("连接进行中又点了一次：第二次不发请求，敲门只有一次")
    func connectIsSingleFlight() async throws {
        let h = await AuthHarness.firstLaunch()
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        h.transport.hold(AuthHarness.knockKey)
        let target = try link()

        let first = Task { await h.store.connect(link: target) }
        #expect(await eventually { h.transport.arrivals(AuthHarness.knockKey) == 1 })
        #expect(await h.store.connect(link: target) == nil)
        h.transport.release(AuthHarness.knockKey)
        #expect(await first.value == nil)

        #expect(h.transport.arrivals(AuthHarness.knockKey) == 1)
        #expect(h.store.phase == .needsLogin)
    }

    @Test("手动填写服务器地址与口令连接：与粘贴链接等价")
    func connectManually() async throws {
        let h = await AuthHarness.firstLaunch()
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        let server = try #require(ServerAddress("box.example.test"))
        let secret = try #require(GateSecret(AuthFixture.secret))

        #expect(await h.store.connect(to: server, secret: secret) == nil)
        #expect(h.store.phase == .needsLogin)
        #expect(h.store.server == server)
    }
}
