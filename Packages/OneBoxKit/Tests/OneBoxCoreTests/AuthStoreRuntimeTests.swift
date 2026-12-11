import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

/// 运行中：已经登录着的时候，某个接口回了「请先登录」的 401，要分清是门禁令牌失效还是会话失效。
@Suite("AuthStore：运行中的 401")
@MainActor
struct AuthStoreRuntimeTests {
    private static let things = "GET /api/things"

    /// trigger 模拟某个工具页发了一个调用、服务器回了 401「请先登录」；返回调用方最终拿到的错误。
    private func trigger(_ h: AuthHarness) async -> ApiError {
        h.stub.restub("GET", "/api/things", AuthBody.gateRefused)
        guard let api = h.store.api else {
            Issue.record("状态机还没有 api")
            return ApiError(status: -1, message: "（没有 api）")
        }
        return await failureOf { let _: Empty = try await api.get("/things") }
    }

    @Test("401 且 me 说没登录：会话失效，去登录界面，会话令牌被清掉；口令与门禁令牌留着；调用方仍拿到那个 401")
    func sessionDied() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub("GET", "/api/auth/me", AuthBody.guest)

        let error = await trigger(h)

        #expect(isGateRefusal(error))
        #expect(h.store.phase == .needsLogin)
        #expect(h.sentLines.suffix(2) == [Self.things, AuthHarness.meKey])
        let snapshot = h.vault.load()
        #expect(snapshot.sessionToken == nil)
        #expect(snapshot.secret?.revealed == AuthFixture.secret)
        #expect(snapshot.gateToken?.revealed == AuthFixture.gateToken)
    }

    @Test("401 且 me 也是 401（门禁令牌失效）：静默敲门换令牌，再问一次，身份按最新的 me 刷新")
    func gateTokenDied() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub(
            "GET", "/api/auth/me", AuthBody.gateRefused, AuthBody.signedIn(isSuper: false, apps: ["files"]))
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knock(AuthFixture.renewedGateToken))

        _ = await trigger(h)

        let member = Identity(email: AuthFixture.email, canLogout: true, isSuper: false, apps: ["files"])
        #expect(h.store.phase == .ready(member))
        #expect(h.sentLines.suffix(4) == [Self.things, AuthHarness.meKey, AuthHarness.knockKey, AuthHarness.meKey])
        #expect(h.lastMe?.header("X-Gate-Token") == AuthFixture.renewedGateToken)
        let snapshot = h.vault.load()
        #expect(snapshot.gateToken?.revealed == AuthFixture.renewedGateToken)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
    }

    @Test("401、me 也 401、静默敲门又被 404：口令作废，去连接界面")
    func gateTokenDiedAndSecretRejected() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused)
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knockRejected)

        _ = await trigger(h)

        #expect(h.store.phase == .needsKnock(.rejected))
        #expect(h.vault.load().secret == nil)
        #expect(h.vault.load().gateToken == nil)
    }

    @Test("同时来五个 401：只重新判定一次（一次 me），五个调用方各自拿到 401")
    func fiveConcurrentUnauthorized() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub("GET", "/api/auth/me", AuthBody.guest)
        h.stub.restub("GET", "/api/things", AuthBody.gateRefused)
        // 把 me 扣在半路，五个 401 都收到之后再放行：这样它们是真的叠在一起。
        h.transport.hold(AuthHarness.meKey)
        let before = h.transport.arrivals(AuthHarness.meKey)
        let api = h.store.api!
        let calls = (0..<5).map { _ in
            Task { await failureOf { let _: Empty = try await api.get("/things") } }
        }

        #expect(await eventually { h.transport.arrivals(AuthHarness.meKey) == before + 1 })
        #expect(await eventually { h.stub.requests("GET", "/api/things").count == 5 })
        h.transport.release(AuthHarness.meKey)

        var errors: [ApiError] = []
        for call in calls { errors.append(await call.value) }
        #expect(errors.count == 5)
        #expect(errors.allSatisfy { isGateRefusal($0) })
        #expect(h.transport.arrivals(AuthHarness.meKey) == before + 1)
        #expect(h.store.phase == .needsLogin)
    }

    @Test("重新判定时网络不通：没有定论，保持已登录，不清任何凭据，只在日志里记一笔")
    func inconclusiveKeepsReady() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub("GET", "/api/auth/me", AuthBody.offline)
        h.stub.restub("POST", "/api/gate/knock", AuthBody.offline)

        let error = await trigger(h)

        #expect(isGateRefusal(error))
        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.log.events.contains(.recheckInconclusive))
        let snapshot = h.vault.load()
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
        #expect(snapshot.secret?.revealed == AuthFixture.secret)
        #expect(snapshot.gateToken?.revealed == AuthFixture.gateToken)
    }

    @Test("还没登录（在登录界面）时收到 401：不重新判定，没有什么好判定的")
    func ignoredWhenNotSignedIn() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()
        #expect(h.store.phase == .needsLogin)
        let before = h.count(AuthHarness.meKey)

        _ = await trigger(h)

        #expect(h.count(AuthHarness.meKey) == before)
        #expect(h.store.phase == .needsLogin)
    }

    @Test("别的 401（比如登录接口自己的「验证码不正确」）不会触发重新判定")
    func otherUnauthorizedIsNotRechecked() async {
        let h = await AuthHarness.signedIn()
        h.stub.stub("GET", "/api/other", .apiFailure(status: 401, message: Messages.wrongCode))
        let api = h.store.api!
        let error = await failureOf { let _: Empty = try await api.get("/other") }

        #expect(error.message == Messages.wrongCode)
        #expect(h.count(AuthHarness.meKey) == 1)
        #expect(h.store.phase == .ready(superIdentity))
    }

    // MARK: 静默敲门的节流

    @Test("静默敲门至少隔 30 秒：30 秒内不敲第二次、保持已登录；过了才放行")
    func silentKnockThrottle() async {
        let h = await AuthHarness.signedIn()
        // 第一次：门禁令牌失效，敲门成功，me 恢复。
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused, AuthBody.signedIn())
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knock(AuthFixture.renewedGateToken))
        _ = await trigger(h)
        #expect(h.count(AuthHarness.knockKey) == 1)
        #expect(h.store.phase == .ready(superIdentity))

        // 十秒后又是 401，门禁令牌还是被拒：想再敲门，被节流，保持原状。
        h.time.advance(by: 10)
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused)
        _ = await trigger(h)
        #expect(h.count(AuthHarness.knockKey) == 1)
        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.log.events.contains(.knockThrottled))

        // 距第一次 31 秒：放行。
        h.time.advance(by: 21)
        _ = await trigger(h)
        #expect(h.count(AuthHarness.knockKey) == 2)
    }

    @Test("系统时间被往回拨：不会因为算出负的间隔就一直被节流")
    func throttleSurvivesClockGoingBackwards() async {
        let h = await AuthHarness.signedIn()
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused, AuthBody.signedIn())
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knock(AuthFixture.renewedGateToken))
        _ = await trigger(h)

        h.time.advance(by: -3_600)
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused)
        _ = await trigger(h)
        #expect(h.count(AuthHarness.knockKey) == 2)
    }

    // MARK: 续期

    @Test("响应头里的新门禁令牌：存进钥匙串，下一个请求就用它")
    func renewedGateToken() async throws {
        let h = await AuthHarness.signedIn()
        h.stub.stub(
            "GET", "/api/things", .ok(.null, headers: ["X-Gate-Token-Renewed": AuthFixture.renewedGateToken]))
        let api = h.store.api!
        let _: Empty = try await api.get("/things")

        #expect(h.vault.load().gateToken?.revealed == AuthFixture.renewedGateToken)
        #expect(h.log.events.contains(.gateTokenRenewed))

        h.stub.stub("GET", "/api/next", .ok(.null))
        let _: Empty = try await api.get("/next")
        #expect(h.stub.requests("GET", "/api/next").first?.header("X-Gate-Token") == AuthFixture.renewedGateToken)
    }

    @Test("形状不对的「新令牌」不收：钥匙串里的令牌不变")
    func malformedRenewalIgnored() async throws {
        let h = await AuthHarness.signedIn()
        h.stub.stub("GET", "/api/things", .ok(.null, headers: ["X-Gate-Token-Renewed": "不是令牌"]))
        let api = h.store.api!
        let _: Empty = try await api.get("/things")

        #expect(h.vault.load().gateToken?.revealed == AuthFixture.gateToken)
        #expect(!h.log.events.contains(.gateTokenRenewed))
    }
}
