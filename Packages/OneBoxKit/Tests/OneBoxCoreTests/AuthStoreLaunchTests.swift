import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

/// 启动流程：读钥匙串 → 必要时静默敲门 → 问 `me` → 落到某个状态。
/// 每个用例是 `docs/ios.md` 里认证状态机各个状态与出口之一的一次实际走法。
@Suite("AuthStore：启动")
@MainActor
struct AuthStoreLaunchTests {
    // MARK: 没有凭据

    @Test("首次启动：什么凭据都没有，直接去连接界面，一个请求也不发")
    func firstLaunch() async {
        let h = AuthHarness(server: nil)
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.store.server == nil)
        #expect(h.store.api == nil)
        #expect(h.stub.sent.isEmpty)
    }

    @Test("只记着服务器地址、没有口令也没有令牌：去连接界面，地址留着，不发请求")
    func serverWithoutCredentials() async {
        let h = AuthHarness()
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.store.server?.host == AuthFixture.host)
        #expect(h.stub.sent.isEmpty)
    }

    @Test("门禁令牌已过期而且没有口令可用来重新敲门：去连接界面，不发请求")
    func expiredTokenWithoutSecret() async {
        let h = AuthHarness(gateToken: AuthFixture.expiredGateToken, session: AuthFixture.sessionToken)
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.stub.sent.isEmpty)
    }

    // MARK: 令牌有效，直接问我是谁

    @Test("令牌有效、me 说已登录：直接进入 ready，请求带着两个令牌，不敲门")
    func signedInAtLaunch() async throws {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn())
        await h.store.start()

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.store.api != nil)
        #expect(h.sentLines == [AuthHarness.meKey])
        let request = try #require(h.lastMe)
        #expect(request.header("X-Gate-Token") == AuthFixture.gateToken)
        #expect(request.header("Authorization") == "Bearer \(AuthFixture.sessionToken)")
    }

    @Test("成员登录：身份带着被授权的应用，按授权判断能用什么")
    func memberAtLaunch() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn(isSuper: false, apps: ["files"]))
        await h.store.start()

        #expect(
            h.store.phase
                == .ready(Identity(email: AuthFixture.email, canLogout: true, isSuper: false, apps: ["files"])))
        #expect(h.store.canUse("files"))
        #expect(!h.store.canUse("binance"))
        #expect(!h.store.canUse("files", superOnly: true))
    }

    @Test("令牌有效、me 说没登录：去登录界面，已经失效的会话令牌被清掉，门禁令牌留着")
    func guestDropsDeadSession() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()

        #expect(h.store.phase == .needsLogin)
        #expect(h.vault.load().sessionToken == nil)
        #expect(h.vault.load().gateToken?.revealed == AuthFixture.gateToken)
    }

    @Test("令牌有效、没有会话、me 说没登录：去登录界面")
    func guestWithoutSession() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()
        #expect(h.store.phase == .needsLogin)
        #expect(h.lastMe?.header("Authorization") == nil)
    }

    // MARK: 有口令没令牌：静默敲门

    @Test("有口令没令牌，静默敲门成功：存下新令牌，再问 me")
    func silentKnockSucceeds() async {
        let h = AuthHarness(secret: AuthFixture.secret)
        h.stubKnockOK(AuthFixture.gateToken)
        h.stubMe(AuthBody.guest)
        await h.store.start()

        #expect(h.store.phase == .needsLogin)
        #expect(h.sentLines == [AuthHarness.knockKey, AuthHarness.meKey])
        #expect(h.lastMe?.header("X-Gate-Token") == AuthFixture.gateToken)
        #expect(h.vault.load().gateToken?.revealed == AuthFixture.gateToken)
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
    }

    @Test("静默敲门时服务器说 404：立刻清掉口令与令牌，去连接界面说口令不对；会话令牌与服务器地址不动")
    func silentKnockRejected() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.expiredGateToken, session: AuthFixture.sessionToken)
        h.stubKnock(AuthBody.knockRejected)
        await h.store.start()

        #expect(h.store.phase == .needsKnock(.rejected))
        #expect(h.sentLines == [AuthHarness.knockKey])
        let snapshot = h.vault.load()
        #expect(snapshot.secret == nil)
        #expect(snapshot.gateToken == nil)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
        #expect(snapshot.server?.host == AuthFixture.host)
        #expect(h.log.events.contains(.knockRejected))
    }

    @Test("静默敲门被限流（429）：连不上，凭据一概不动")
    func silentKnockRateLimited() async {
        let h = AuthHarness(secret: AuthFixture.secret, session: AuthFixture.sessionToken)
        h.stubKnock(.apiFailure(status: 429, message: Messages.tooManyRequests, headers: ["Retry-After": "600"]))
        await h.store.start()

        #expect(h.store.phase == .unreachable(Messages.tooManyRequests))
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
        #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
        #expect(h.count(AuthHarness.meKey) == 0)
    }

    @Test("静默敲门时断网：连不上，凭据一概不动")
    func silentKnockOffline() async {
        let h = AuthHarness(secret: AuthFixture.secret, session: AuthFixture.sessionToken)
        h.stubKnock(AuthBody.offline)
        await h.store.start()

        #expect(h.store.phase == .unreachable(Messages.networkFailure))
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
        #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
    }

    @Test("令牌已过期且有口令：先敲门换新令牌再问 me")
    func expiredTokenIsRenewed() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.expiredGateToken, session: AuthFixture.sessionToken)
        h.stubKnockOK(AuthFixture.renewedGateToken)
        h.stubMe(AuthBody.signedIn())
        await h.store.start()

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.sentLines == [AuthHarness.knockKey, AuthHarness.meKey])
        #expect(h.lastMe?.header("X-Gate-Token") == AuthFixture.renewedGateToken)
        #expect(h.vault.load().gateToken?.revealed == AuthFixture.renewedGateToken)
    }

    @Test("剩余不足 60 秒就换新的：59 秒要敲门，60 秒与更长不用")
    func renewalThreshold() async {
        for (remaining, knocks) in [(59, true), (60, false), (61, false)] {
            let expiring = Int(AuthFixture.now.timeIntervalSince1970) + remaining
            let token = AuthFixture.makeGateToken(expiring: expiring, fill: "5")
            let h = AuthHarness(secret: AuthFixture.secret, gateToken: token)
            h.stubKnockOK(AuthFixture.gateToken)
            h.stubMe(AuthBody.guest)
            await h.store.start()
            #expect(h.count(AuthHarness.knockKey) == (knocks ? 1 : 0), "剩余 \(remaining) 秒")
        }
    }

    @Test("令牌快到期但没有口令可敲门：只要还没过期，就继续用它去问 me")
    func almostExpiredWithoutSecret() async {
        let h = AuthHarness(gateToken: AuthFixture.almostExpiredGateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.signedIn())
        await h.store.start()

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.sentLines == [AuthHarness.meKey])
        #expect(h.lastMe?.header("X-Gate-Token") == AuthFixture.almostExpiredGateToken)
    }

    // MARK: me 失败

    @Test("me 回 401「请先登录」（门禁令牌失效）：用口令静默敲门，换了令牌再问一次")
    func meGateRefusedThenKnock() async {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.gateToken)
        h.stub.restub("GET", "/api/auth/me", AuthBody.gateRefused, AuthBody.guest)
        h.stubKnockOK(AuthFixture.renewedGateToken)
        await h.store.start()

        #expect(h.store.phase == .needsLogin)
        #expect(h.sentLines == [AuthHarness.meKey, AuthHarness.knockKey, AuthHarness.meKey])
        #expect(h.lastMe?.header("X-Gate-Token") == AuthFixture.renewedGateToken)
        #expect(h.vault.load().gateToken?.revealed == AuthFixture.renewedGateToken)
    }

    @Test("me 回 401 而且没有口令：去连接界面")
    func meGateRefusedWithoutSecret() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.gateRefused)
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.sentLines == [AuthHarness.meKey])
    }

    @Test("me 回 401，静默敲门又被 404：清口令，去连接界面说口令不对")
    func meGateRefusedThenRejected() async {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.gateRefused)
        h.stubKnock(AuthBody.knockRejected)
        await h.store.start()

        #expect(h.store.phase == .needsKnock(.rejected))
        #expect(h.vault.load().secret == nil)
        #expect(h.vault.load().gateToken == nil)
    }

    @Test("me 被断开连接（线上令牌失效的症状）：静默敲门，成功了再问一次")
    func meDisconnectedThenKnock() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stub.restub("GET", "/api/auth/me", .failure(URLError(.networkConnectionLost)), AuthBody.signedIn())
        h.stubKnockOK(AuthFixture.renewedGateToken)
        await h.store.start()

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.sentLines == [AuthHarness.meKey, AuthHarness.knockKey, AuthHarness.meKey])
    }

    @Test("me 断连，敲门也断连：真的没网，连不上；凭据一概不动")
    func offlineKeepsEverything() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.offline)
        h.stubKnock(AuthBody.offline)
        await h.store.start()

        #expect(h.store.phase == .unreachable(Messages.networkFailure))
        let snapshot = h.vault.load()
        #expect(snapshot.secret?.revealed == AuthFixture.secret)
        #expect(snapshot.gateToken?.revealed == AuthFixture.gateToken)
        #expect(snapshot.sessionToken == AuthFixture.sessionToken)
        #expect(snapshot.server?.host == AuthFixture.host)
    }

    @Test("me 断连而且没有口令：连不上，不敲门")
    func offlineWithoutSecret() async {
        let h = AuthHarness(gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.offline)
        await h.store.start()

        #expect(h.store.phase == .unreachable(Messages.networkFailure))
        #expect(h.sentLines == [AuthHarness.meKey])
        #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
    }

    @Test("刚换的新令牌 me 还是 401：不再循环敲门，说令牌没被接受；一次敲门、两次 me")
    func freshTokenRefusedAgain() async {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.gateToken)
        h.stubMe(AuthBody.gateRefused)
        h.stubKnockOK(AuthFixture.renewedGateToken)
        await h.store.start()

        #expect(h.store.phase == .unreachable(AuthMessages.gateTokenRefusedAgain))
        #expect(h.sentLines == [AuthHarness.meKey, AuthHarness.knockKey, AuthHarness.meKey])
    }

    @Test("启动时先敲了门、me 又是 401：同样不再敲第二次")
    func knockedAtLaunchThenRefused() async {
        let h = AuthHarness(secret: AuthFixture.secret, gateToken: AuthFixture.expiredGateToken)
        h.stubMe(AuthBody.gateRefused)
        h.stubKnockOK(AuthFixture.renewedGateToken)
        await h.store.start()

        #expect(h.store.phase == .unreachable(AuthMessages.gateTokenRefusedAgain))
        #expect(h.count(AuthHarness.knockKey) == 1)
    }

    @Test("服务器出错（5xx）或回了看不懂的东西：连不上，附上原因；不敲门，凭据不动")
    func serverErrors() async {
        let cases: [(StubOutcome, String)] = [
            (
                .text("<html>bad gateway</html>", status: 502, contentType: "text/html"),
                Messages.serviceUnavailable(status: 502)
            ),
            (.ok("出错了"), Messages.unrecognisedResponse),
        ]
        for (outcome, message) in cases {
            let h = AuthHarness(
                secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
            h.stubMe(outcome)
            await h.store.start()
            #expect(h.store.phase == .unreachable(message))
            #expect(h.sentLines == [AuthHarness.meKey])
            #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
        }
    }

    // MARK: 重试与重新敲门

    @Test("连不上之后点重试：回到启动中，网络好了就进入 ready；重试不受静默敲门的节流")
    func retry() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.offline)
        h.stubKnock(AuthBody.offline)
        await h.store.start()
        #expect(h.store.phase == .unreachable(Messages.networkFailure))
        #expect(h.count(AuthHarness.knockKey) == 1)

        // 一秒后用户点重试：虽然离上一次静默敲门还不到 30 秒，也要再试，因为是用户要的。
        h.time.advance(by: 1)
        h.stub.restub("GET", "/api/auth/me", AuthBody.offline, AuthBody.signedIn())
        h.stub.restub("POST", "/api/gate/knock", AuthBody.knock(AuthFixture.renewedGateToken))
        await h.store.retry()

        #expect(h.store.phase == .ready(superIdentity))
        #expect(h.count(AuthHarness.knockKey) == 2)
        #expect(h.log.events.contains(.phaseChanged(.launching)))
    }

    @Test("只有「连不上」的状态才能重试，别的状态下点了没有任何反应")
    func retryOnlyWhenUnreachable() async {
        let h = AuthHarness(server: nil)
        await h.store.start()
        await h.store.retry()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.stub.sent.isEmpty)
    }

    @Test("连不上时选「重新敲门」：去连接界面，凭据不清")
    func restartKnock() async {
        let h = AuthHarness(
            secret: AuthFixture.secret, gateToken: AuthFixture.gateToken, session: AuthFixture.sessionToken)
        h.stubMe(AuthBody.offline)
        h.stubKnock(AuthBody.offline)
        await h.store.start()
        h.store.restartKnock()

        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.vault.load().secret?.revealed == AuthFixture.secret)
        #expect(h.vault.load().sessionToken == AuthFixture.sessionToken)
    }

    // MARK: 钥匙串出毛病

    @Test("钥匙串读不出来：当作没有凭据，去连接界面；日志里记下有几项读不出来")
    func vaultReadFailure() async {
        let h = AuthHarness(secrets: BrokenSecretStore())
        await h.store.start()
        #expect(h.store.phase == .needsKnock(.initial))
        #expect(h.log.events.contains(.vaultReadFailed(count: 3)))
    }
}
