import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxShell

@Suite("ConnectModel：连接界面的逻辑")
@MainActor
struct ConnectModelTests {
    // MARK: 粘贴链接

    @Test("粘贴一条合法的链接并连接：向链接里的服务器敲门，成功后清空输入、进入登录")
    func connectsWithAPastedLink() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockOK)
        h.stub.stub("GET", "/api/auth/me", AuthSample.guest)
        let model = ConnectModel(auth: h.auth)

        model.updateLink("  \(AuthSample.link)\n")
        await model.connect()

        #expect(h.auth.phase == .needsLogin)
        #expect(h.auth.server?.host == AuthSample.host)
        #expect(model.link == "", "连接成功后口令不能还留在输入框里")
        #expect(model.notice == nil)
        #expect(model.isConnecting == false)
        let knock = h.sent("POST", "/api/gate/knock")
        #expect(knock.count == 1)
        #expect(knock.first?.url?.host == AuthSample.host)
        #expect(knock.first?.bodyText?.contains(AuthSample.secret) == true, "敲门的请求体里要带着口令")
    }

    @Test(
        "格式不对的链接不会发出任何请求：错误挂在输入框上，说的是链接哪里不对",
        arguments: [
            ("", KnockLinkError.empty),
            (AuthSample.secret, .unsupportedScheme),
            ("https://box.example.test", .noSecret),
            ("https://box.example.test/short", .badSecret),
            ("https://box.example.test/a/FixtureSecret_0000000001", .badPath),
        ])
    func aMalformedLinkNeverLeavesTheDevice(text: String, reason: KnockLinkError) async {
        let h = await AuthModelHarness.firstLaunch()
        let model = ConnectModel(auth: h.auth)

        model.updateLink(text)
        await model.connect()

        #expect(model.linkError == reason.message)
        #expect(model.isConnecting == false)
        #expect(h.stub.sent.isEmpty)
        #expect(h.auth.phase == .needsKnock(.initial))
    }

    @Test("服务器不认口令：留在连接界面，提示口令不对或已更换，输入留着方便改")
    func aRejectedSecretStaysOnTheScreen() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        let model = ConnectModel(auth: h.auth)

        model.updateLink(AuthSample.link)
        await model.connect()

        #expect(model.notice == AuthMessages.knockRejected)
        #expect(model.link == AuthSample.link)
        #expect(h.auth.phase == .needsKnock(.initial))
        #expect(h.auth.server == nil, "没敲开的服务器不能被记住")
    }

    @Test(
        "敲门失败的其他样子各用各的话：限流、断网、超时、被系统拒绝的明文 http",
        arguments: [
            (StubOutcome.bytes(Data(), status: 429), Messages.tooManyRequests),
            (StubOutcome.failure(URLError(.notConnectedToInternet)), Messages.networkFailure),
            (StubOutcome.failure(URLError(.timedOut)), Messages.requestTimeout),
            (
                StubOutcome.failure(URLError(.appTransportSecurityRequiresSecureConnection)),
                AuthMessages.insecureConnection
            ),
        ])
    func otherKnockFailuresSayWhatWentWrong(outcome: StubOutcome, message: String) async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", outcome)
        let model = ConnectModel(auth: h.auth)

        model.updateLink(AuthSample.link)
        await model.connect()

        #expect(model.notice == message)
        #expect(h.auth.phase == .needsKnock(.initial))
    }

    @Test("连接进行中再点连接不会再敲一次门；任务被取消时也不当作成功，输入照留")
    func aSecondTapWhileConnectingDoesNothing() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", .hang)
        let model = ConnectModel(auth: h.auth)
        model.updateLink(AuthSample.link)

        let first = Task { await model.connect() }
        #expect(await eventually { model.isConnecting })
        await model.connect()
        #expect(h.sent("POST", "/api/gate/knock").count == 1)
        #expect(model.isConnecting, "第二下点击不能把「进行中」冲掉：第一次还没结束")

        await settle(first)
        #expect(model.isConnecting == false)
        #expect(model.link == AuthSample.link, "没连上就不能把输入清掉")
        #expect(h.auth.phase == .needsKnock(.initial))
    }

    // MARK: 手动填写

    @Test("手动填写：服务器地址不写协议当 https；口令前后的空白去掉；成功后两个输入都清空")
    func connectsWithManualEntries() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockOK)
        h.stub.stub("GET", "/api/auth/me", AuthSample.guest)
        let model = ConnectModel(auth: h.auth)

        model.switchMode()
        model.updateServer(AuthSample.host)
        model.updateSecret(" \(AuthSample.secret)\n")
        await model.connect()

        #expect(model.mode == .manual)
        #expect(h.auth.phase == .needsLogin)
        #expect(h.auth.server?.url.absoluteString == AuthSample.server)
        #expect(model.serverText == "")
        #expect(model.secretText == "")
    }

    @Test("手动填写：两项都有问题就同时指出，不发请求")
    func manualEntriesAreValidatedTogether() async {
        let h = await AuthModelHarness.firstLaunch()
        let model = ConnectModel(auth: h.auth)
        model.switchMode()

        await model.connect()
        #expect(model.serverError == ConnectMessages.serverRequired)
        #expect(model.secretError == ConnectMessages.secretRequired)

        model.updateServer("a b")
        model.updateSecret("short")
        await model.connect()
        #expect(model.serverError == ConnectMessages.serverInvalid)
        #expect(model.secretError == ConnectMessages.secretInvalid)
        #expect(h.stub.sent.isEmpty)
    }

    @Test("手动填写能连内网的 http 地址与端口")
    func manualEntryAcceptsALANAddress() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockOK)
        h.stub.stub("GET", "/api/auth/me", AuthSample.guest)
        let model = ConnectModel(auth: h.auth)

        model.switchMode()
        model.updateServer("http://192.0.2.7:18080")
        model.updateSecret(AuthSample.secret)
        await model.connect()

        #expect(h.auth.server?.url.absoluteString == "http://192.0.2.7:18080")
    }

    // MARK: 提示的来去

    @Test("重新输入就是开始改正：旧的错误与提示都撤掉")
    func editingClearsTheComplaints() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        let model = ConnectModel(auth: h.auth)

        model.updateLink("nope")
        await model.connect()
        #expect(model.linkError != nil)
        model.updateLink("https://box.example.test/FixtureSecret_0000000001")
        #expect(model.linkError == nil)

        await model.connect()
        #expect(model.notice == AuthMessages.knockRejected)
        model.updateLink(AuthSample.link + " ")
        #expect(model.notice == nil)

        model.switchMode()
        await model.connect()
        #expect(model.serverError != nil)
        model.switchMode()
        #expect(model.serverError == nil, "换了填法，另一种填法的错误不该跟着过来")
    }

    @Test("换了填法，上一次失败的提示也一起撤掉")
    func switchingModeDropsTheLastFailure() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        let model = ConnectModel(auth: h.auth)
        model.updateLink(AuthSample.link)
        await model.connect()
        #expect(model.notice == AuthMessages.knockRejected)

        model.switchMode()

        #expect(model.notice == nil, "那句话说的是上一种填法里的内容")
    }

    @Test("改哪一项就撤哪一项的错误：服务器地址与口令各管各的")
    func editingOneFieldClearsOnlyItsOwnError() async {
        let h = await AuthModelHarness.firstLaunch()
        let model = ConnectModel(auth: h.auth)
        model.switchMode()
        await model.connect()
        #expect(model.serverError != nil)
        #expect(model.secretError != nil)

        model.updateServer("a")
        #expect(model.serverError == nil)
        #expect(model.secretError != nil, "没动口令，它的错误还要留着")

        model.updateSecret("b")
        #expect(model.secretError == nil)
    }

    @Test("只有空白的服务器地址与口令算没填：说「请先填写」，而不是「不对」")
    func blankEntriesCountAsMissing() async {
        let h = await AuthModelHarness.firstLaunch()
        let model = ConnectModel(auth: h.auth)
        model.switchMode()
        model.updateServer("   ")
        model.updateSecret(" \n ")

        await model.connect()

        #expect(model.serverError == ConnectMessages.serverRequired)
        #expect(model.secretError == ConnectMessages.secretRequired)
        #expect(h.stub.sent.isEmpty)
    }

    @Test("再点连接时，上一次失败的话先撤掉，不等这一次出结果")
    func retryingClearsTheLastFailureAtOnce() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        h.stub.stub("POST", "/api/gate/knock", .hang)
        let model = ConnectModel(auth: h.auth)
        model.updateLink(AuthSample.link)
        await model.connect()
        #expect(model.notice == AuthMessages.knockRejected)

        let second = Task { await model.connect() }
        #expect(await eventually { model.isConnecting })

        #expect(model.notice == nil, "正在重试，上一次的失败不该还挂在界面上")
        await settle(second)
    }

    @Test("门敲开了、随后问「我是谁」又被拒绝：留在连接界面，输入留着，被拒绝的话照样要说")
    func aGateRefusedRightAfterKnockingStillSaysSo() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockOK)
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        h.stub.stub("GET", "/api/auth/me", AuthSample.gateRefused)
        let model = ConnectModel(auth: h.auth)
        model.updateLink(AuthSample.link)

        await model.connect()

        #expect(h.auth.phase == .needsKnock(.rejected))
        #expect(model.link == AuthSample.link)
        #expect(model.notice == AuthMessages.knockRejected)
    }

    @Test("口令被服务器拒绝而回到连接界面时，一进来就有「口令不对或已更换」，重新输入后撤掉")
    func rejectedGateShowsTheNoticeOnArrival() async {
        let h = AuthModelHarness(server: AuthSample.server, secret: AuthSample.secret)
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockRejected)
        await h.auth.start()
        let model = ConnectModel(auth: h.auth)

        #expect(h.auth.phase == .needsKnock(.rejected))
        #expect(model.notice == AuthMessages.knockRejected)

        model.updateLink("h")
        #expect(model.notice == nil)
    }

    @Test("第一次启动没有任何提示")
    func firstLaunchHasNoNotice() async {
        let h = await AuthModelHarness.firstLaunch()

        #expect(ConnectModel(auth: h.auth).notice == nil)
    }

    @Test("口令与链接不进日志")
    func secretsStayOutOfTheLog() async {
        let h = await AuthModelHarness.firstLaunch()
        h.stub.stub("POST", "/api/gate/knock", AuthSample.knockOK)
        h.stub.stub("GET", "/api/auth/me", AuthSample.guest)
        let model = ConnectModel(auth: h.auth)

        model.updateLink(AuthSample.link)
        await model.connect()

        #expect(!h.log.text.contains(AuthSample.secret))
    }
}
