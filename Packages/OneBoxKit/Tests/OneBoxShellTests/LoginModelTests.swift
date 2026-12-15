import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxShell

@Suite("LoginModel：登录界面的逻辑")
@MainActor
struct LoginModelTests {
    private func model(_ h: AuthModelHarness) -> LoginModel {
        let time = h.time
        return LoginModel(auth: h.auth, now: { time.date })
    }

    // MARK: 要验证码

    @Test("没填邮箱就要验证码：提示请输入邮箱地址，焦点回到邮箱，不发请求")
    func askingWithoutAnEmailComplains() async {
        let h = await AuthModelHarness.atLogin()
        let model = model(h)

        await model.sendCode()

        #expect(model.emailError == LoginRules.emailRequired)
        #expect(model.focus == .email)
        #expect(h.sent("POST", "/api/auth/send-code").isEmpty)
    }

    @Test("要到验证码：开始冷却，焦点去验证码框，出现「若这个邮箱有权访问」的提示")
    func askingStartsTheCooldownAndMovesOn() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)

        model.updateEmail("  \(AuthSample.email) ")
        #expect(model.sendLabel(at: h.time.date) == LoginRules.sendCodeLabel)
        await model.sendCode()

        #expect(model.focus == .code)
        #expect(model.asked)
        #expect(model.codeHint == LoginRules.codeSentHint)
        #expect(model.isSending == false)
        #expect(model.emailError == nil)
        let requests = h.sent("POST", "/api/auth/send-code")
        #expect(requests.count == 1)
        #expect(requests.first?.bodyText == #"{"email":"\#(AuthSample.email)"}"#, "发出去的邮箱要去掉首尾的空白")
    }

    @Test("冷却中按钮写剩几秒，按秒往下数；数完写「重新发送」，并且又能要了")
    func theLabelCountsDown() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent(seconds: 60))
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()

        #expect(model.sendLabel(at: h.time.date) == "60 秒后重发")
        #expect(model.isWaiting(at: h.time.date))
        h.time.advance(by: 59.2)
        #expect(model.sendLabel(at: h.time.date) == "1 秒后重发")
        h.time.advance(by: 0.8)
        #expect(model.sendLabel(at: h.time.date) == LoginRules.resendLabel)
        #expect(model.isWaiting(at: h.time.date) == false)

        await model.sendCode()
        #expect(h.sent("POST", "/api/auth/send-code").count == 2)
    }

    @Test("冷却中再要什么也不做：不发请求")
    func askingDuringTheCooldownDoesNothing() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()

        await model.sendCode()

        #expect(h.sent("POST", "/api/auth/send-code").count == 1)
    }

    @Test("冷却中再要，焦点也不被抢走：用户已经点回了邮箱框")
    func askingDuringTheCooldownLeavesTheFocusAlone() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()
        model.focus = .email

        await model.sendCode()

        #expect(model.focus == .email)
    }

    @Test("邮箱只有空白也算没填：提示请输入邮箱地址，焦点回到邮箱，不发请求")
    func aBlankEmailCountsAsMissing() async {
        let h = await AuthModelHarness.atLogin()
        let model = model(h)
        model.updateEmail("   ")

        await model.sendCode()
        #expect(model.emailError == LoginRules.emailRequired)
        #expect(model.focus == .email)
        #expect(h.sent("POST", "/api/auth/send-code").isEmpty)

        model.focus = nil
        model.updateEmail("  \n ")
        model.updateCode(AuthSample.code)
        await model.submit()
        #expect(model.emailError == LoginRules.emailRequired)
        #expect(model.focus == .email)
        #expect(h.sent("POST", "/api/auth/login").isEmpty)
    }

    @Test("冷却按邮箱分别计：换一个邮箱按钮重新可用、提示消失；换回来冷却还在")
    func cooldownBelongsToTheEmail() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()

        model.updateEmail("other@example.test")
        #expect(model.asked == false)
        #expect(model.codeHint == nil)
        #expect(model.sendLabel(at: h.time.date) == LoginRules.sendCodeLabel)
        #expect(model.isWaiting(at: h.time.date) == false)

        model.updateEmail(" \(AuthSample.email.uppercased()) ")
        #expect(model.isWaiting(at: h.time.date), "大小写与首尾空白不算另一个邮箱")
    }

    @Test("要验证码失败：服务器的原话挂在邮箱上，没有冷却，焦点不动")
    func aFailedAskShowsTheServersWords() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.invalidEmail)
        let model = model(h)

        model.updateEmail("not-an-email")
        await model.sendCode()

        #expect(model.emailError == "请输入有效的邮箱地址")
        #expect(model.asked == false)
        #expect(model.focus == nil)
        #expect(model.isSending == false)
    }

    @Test("门禁令牌中途失效、已经自动重新建立：不把「请先登录」摆在邮箱下面，说连接已重建、请再试")
    func aRenewedGateIsNotReportedAsPleaseLogIn() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.gateRefused)
        let model = model(h)

        model.updateEmail(AuthSample.email)
        await model.sendCode()

        #expect(model.emailError == AuthMessages.gateRenewed)
    }

    // MARK: 输入

    @Test("验证码只留数字、最多 6 位：粘贴时带进来的空格、横线、字母都去掉，全角数字不算")
    func theCodeKeepsOnlyDigits() async {
        let h = await AuthModelHarness.atLogin()
        let model = model(h)

        model.updateCode("12 34-5a6789")
        #expect(model.code == "123456")
        model.updateCode("１２３")
        #expect(model.code == "")
        model.updateCode("")
        #expect(model.code == "")
    }

    @Test("重新输入就是开始改正：邮箱改了撤掉邮箱的错误，验证码改了撤掉验证码的错误")
    func editingClearsTheMatchingError() async {
        let h = await AuthModelHarness.atLogin()
        let model = model(h)
        await model.sendCode()
        #expect(model.emailError != nil)

        model.updateEmail(AuthSample.email)
        #expect(model.emailError == nil)

        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        h.stub.stub("POST", "/api/auth/login", AuthSample.wrongCode)
        await model.sendCode()
        model.updateCode(AuthSample.code)
        await model.submit()
        #expect(model.codeError != nil)

        model.updateCode("12345")
        #expect(model.codeError == nil)
    }

    // MARK: 登录

    @Test("回车是「下一步」：还没要过验证码也没填验证码，它就是去要一个，而不是抱怨验证码空着")
    func submitWithoutACodeAsksForOne() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)
        model.updateEmail(AuthSample.email)

        await model.submit()

        #expect(h.sent("POST", "/api/auth/send-code").count == 1)
        #expect(h.sent("POST", "/api/auth/login").isEmpty)
        #expect(model.codeError == nil)
        #expect(model.focus == .code)
    }

    @Test("要过之后验证码还空着就登录：提示请输入验证码，焦点去验证码框，不发请求")
    func submitWithAnEmptyCodeAfterAskingComplains() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()

        await model.submit()

        #expect(model.codeError == LoginRules.codeRequired)
        #expect(model.focus == .code)
        #expect(h.sent("POST", "/api/auth/login").isEmpty)
    }

    @Test("填了验证码没填邮箱就登录：提示请输入邮箱地址，焦点回到邮箱")
    func submitWithoutAnEmailComplains() async {
        let h = await AuthModelHarness.atLogin()
        let model = model(h)
        model.updateCode(AuthSample.code)

        await model.submit()

        #expect(model.emailError == LoginRules.emailRequired)
        #expect(model.focus == .email)
        #expect(h.sent("POST", "/api/auth/login").isEmpty)
    }

    @Test("登录成功：状态机进入已登录，按钮一直转圈不放开，免得再拿用过的验证码换一次必败的登录")
    func signingInSucceeds() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/login", AuthSample.loggedIn())
        let model = model(h)
        model.updateEmail(" \(AuthSample.email) ")
        model.updateCode("123-456")

        await model.submit()

        #expect(h.auth.identity?.email == AuthSample.email)
        #expect(model.isSigningIn, "成功之后页面马上要离开，按钮不放开")
        #expect(model.codeError == nil)
        let requests = h.sent("POST", "/api/auth/login")
        #expect(requests.count == 1)
        #expect(requests.first?.bodyText?.contains(#""code":"123456""#) == true)
        #expect(requests.first?.bodyText?.contains(AuthSample.email) == true)
    }

    @Test("验证码不对：服务器的原话挂在验证码上，按钮放开，焦点回到验证码，仍停在登录界面")
    func aWrongCodeShowsTheServersWords() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/login", AuthSample.wrongCode)
        let model = model(h)
        model.updateEmail(AuthSample.email)
        model.updateCode("000000")

        await model.submit()

        #expect(model.codeError == "验证码不正确或已过期")
        #expect(model.isSigningIn == false)
        #expect(model.focus == .code)
        #expect(h.auth.phase == .needsLogin)
    }

    @Test("再点登录时，上一次的错误先撤掉，不等这一次出结果")
    func tryingAgainClearsTheLastComplaintAtOnce() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/login", AuthSample.wrongCode)
        h.stub.stub("POST", "/api/auth/login", .hang)
        let model = model(h)
        model.updateEmail(AuthSample.email)
        model.updateCode("000000")
        await model.submit()
        #expect(model.codeError == Messages.wrongCode)

        let again = Task { await model.submit() }
        #expect(await eventually { model.isSigningIn })

        #expect(model.codeError == nil, "正在再试，上一次的错误不该还挂着")
        await settle(again)
    }

    @Test("登录进行中，再登录或再要验证码都不会再发请求")
    func nothingElseHappensWhileSigningIn() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/login", .hang)
        let model = model(h)
        model.updateEmail(AuthSample.email)
        model.updateCode(AuthSample.code)

        let first = Task { await model.submit() }
        #expect(await eventually { model.isSigningIn })
        // isSigningIn 在请求发出之前就为真；先等第一次的请求落进记录，后面的 `count == 1` 才是在证明「没有第二次」。
        #expect(await eventually { h.sent("POST", "/api/auth/login").count == 1 })
        await model.submit()
        await model.sendCode()

        #expect(h.sent("POST", "/api/auth/login").count == 1)
        #expect(h.sent("POST", "/api/auth/send-code").isEmpty)
        await settle(first)
    }

    @Test("要验证码进行中，再要或再登录都不会再发请求")
    func nothingElseHappensWhileSending() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", .hang)
        let model = model(h)
        model.updateEmail(AuthSample.email)
        model.updateCode(AuthSample.code)

        let first = Task { await model.sendCode() }
        #expect(await eventually { model.isSending })
        // isSending 在请求发出之前就为真；先等第一次的请求落进记录，后面的 `count == 1` 才是在证明「没有第二次」。
        #expect(await eventually { h.sent("POST", "/api/auth/send-code").count == 1 })
        await model.sendCode()
        await model.submit()

        #expect(h.sent("POST", "/api/auth/send-code").count == 1)
        #expect(h.sent("POST", "/api/auth/login").isEmpty)
        await settle(first)
    }

    @Test("验证码与邮箱不进日志")
    func credentialsStayOutOfTheLog() async {
        let h = await AuthModelHarness.atLogin()
        h.stub.stub("POST", "/api/auth/send-code", AuthSample.codeSent())
        h.stub.stub("POST", "/api/auth/login", AuthSample.loggedIn())
        let model = model(h)
        model.updateEmail(AuthSample.email)
        await model.sendCode()
        model.updateCode(AuthSample.code)
        await model.submit()

        #expect(!h.log.text.contains(AuthSample.code))
        #expect(!h.log.text.contains(AuthSample.email))
    }
}
