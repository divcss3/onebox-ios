import Foundation
import OneBoxCore
import Testing

@Suite("登录规则：验证码、邮箱与文案")
struct LoginRulesTests {
    @Test("验证码只留数字：粘贴时带进来的空格、横线、字母都去掉")
    func codeKeepsDigitsOnly() {
        #expect(LoginRules.normalizedCode("123456") == "123456")
        #expect(LoginRules.normalizedCode("123 456") == "123456")
        #expect(LoginRules.normalizedCode("12-34-56") == "123456")
        #expect(LoginRules.normalizedCode("code: 654321\n") == "654321")
        #expect(LoginRules.normalizedCode("abc") == "")
        #expect(LoginRules.normalizedCode("") == "")
    }

    @Test("验证码最多 6 位：多的截掉")
    func codeIsCapped() {
        #expect(LoginRules.normalizedCode("1234567890") == "123456")
        #expect(LoginRules.codeLength == 6)
    }

    @Test("只认 ASCII 数字：全角数字与别的文字里的数字都不算，与网页的 \\D 一致")
    func onlyASCIIDigits() {
        #expect(LoginRules.normalizedCode("１２３４５６") == "")
        #expect(LoginRules.normalizedCode("٣٤٥") == "")
        #expect(LoginRules.normalizedCode("1２3") == "13")
    }

    @Test("邮箱的比较键：去首尾空白、转小写，换个写法不算另一个邮箱")
    func addressKey() {
        #expect(LoginRules.addressKey("  Me@Example.TEST \n") == "me@example.test")
        #expect(LoginRules.addressKey("me@example.test") == "me@example.test")
    }

    @Test("文案逐字沿用网页")
    func wording() {
        #expect(LoginRules.emailRequired == "请输入邮箱地址")
        #expect(LoginRules.codeRequired == "请输入验证码")
        #expect(LoginRules.sendFailed == "发送失败，请稍后重试")
        #expect(LoginRules.signInFailed == "登录失败，请稍后重试")
        #expect(LoginRules.codeSentHint == "若这个邮箱有权访问，验证码已发出，5 分钟内有效。")
        #expect(LoginRules.codeValidMinutes == 5)
    }
}

@Suite("发送验证码的冷却：按邮箱分别计，按截止时刻算")
struct CodeCooldownTests {
    private let now = AuthFixture.now

    @Test("一开始：没要过，不用等，按钮写「发送验证码」，没有提示")
    func initial() {
        let cooldown = CodeCooldown()
        #expect(!cooldown.asked(for: AuthFixture.email))
        #expect(cooldown.remaining(for: AuthFixture.email, at: now) == 0)
        #expect(!cooldown.isWaiting(for: AuthFixture.email, at: now))
        #expect(cooldown.sendLabel(for: AuthFixture.email, at: now) == "发送验证码")
        #expect(cooldown.hint(for: AuthFixture.email) == nil)
    }

    @Test("要过之后：倒数「N 秒后重发」，冷却一过变成「重新发送」，提示一直在")
    func afterRequesting() {
        var cooldown = CodeCooldown()
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now)
        #expect(cooldown.asked(for: AuthFixture.email))
        #expect(cooldown.isWaiting(for: AuthFixture.email, at: now))
        #expect(cooldown.sendLabel(for: AuthFixture.email, at: now) == "60 秒后重发")
        #expect(cooldown.hint(for: AuthFixture.email) == "若这个邮箱有权访问，验证码已发出，5 分钟内有效。")

        let later = now.addingTimeInterval(60)
        #expect(!cooldown.isWaiting(for: AuthFixture.email, at: later))
        #expect(cooldown.sendLabel(for: AuthFixture.email, at: later) == "重新发送")
        #expect(cooldown.hint(for: AuthFixture.email) != nil)
    }

    @Test("剩余秒数向上取整：还差零点几秒也算一秒，数到 0 才放开")
    func roundsUp() {
        var cooldown = CodeCooldown()
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(0.2)) == 60)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(1)) == 59)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(59.1)) == 1)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(60)) == 0)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(600)) == 0)
    }

    @Test("换一个邮箱不必等；换回来原来那个仍在自己的冷却里")
    func perAddress() {
        var cooldown = CodeCooldown()
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now)
        let other = "other@example.test"
        #expect(!cooldown.asked(for: other))
        #expect(!cooldown.isWaiting(for: other, at: now))
        #expect(cooldown.sendLabel(for: other, at: now) == "发送验证码")
        #expect(cooldown.hint(for: other) == nil)

        cooldown.record(email: other, seconds: 30, at: now.addingTimeInterval(10))
        #expect(cooldown.remaining(for: other, at: now.addingTimeInterval(10)) == 30)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(10)) == 50)
    }

    @Test("邮箱大小写与首尾空白不同也是同一个邮箱")
    func addressSpelling() {
        var cooldown = CodeCooldown()
        cooldown.record(email: "Me@Example.test ", seconds: 60, at: now)
        #expect(cooldown.asked(for: "  me@example.TEST"))
        #expect(cooldown.isWaiting(for: "ME@EXAMPLE.TEST", at: now))
    }

    @Test("再要一次会重新计时；服务器说 0 秒或负数就不等")
    func restartsAndZero() {
        var cooldown = CodeCooldown()
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now)
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now.addingTimeInterval(90))
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(100)) == 50)

        cooldown.record(email: AuthFixture.email, seconds: 0, at: now)
        #expect(!cooldown.isWaiting(for: AuthFixture.email, at: now))
        cooldown.record(email: AuthFixture.email, seconds: -5, at: now)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now) == 0)
        #expect(cooldown.asked(for: AuthFixture.email))
    }

    @Test("系统时钟被往回拨：剩余不会超过当初的冷却时长")
    func clockGoingBackwards() {
        var cooldown = CodeCooldown()
        cooldown.record(email: AuthFixture.email, seconds: 60, at: now)
        #expect(cooldown.remaining(for: AuthFixture.email, at: now.addingTimeInterval(-3600)) == 60)
    }
}
