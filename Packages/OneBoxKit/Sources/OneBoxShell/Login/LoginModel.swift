import Foundation
import Observation
import OneBoxCore

/// LoginModel 是登录界面的逻辑，逐项对应 Web 的 `LoginView.vue`：邮箱要验证码、冷却倒计时、验证码只留数字、
/// 回车是「下一步」、成功后不放开按钮。冷却的账由 `AuthStore.cooldown` 记（按邮箱分别计、按截止时刻算），这里只读它。
@MainActor
@Observable
final class LoginModel {
    /// Field 是登录表单里的两个输入框；`focus` 记着焦点该在哪一个。
    enum Field: Sendable, Equatable {
        case email
        case code
    }

    private(set) var email = ""
    private(set) var code = ""
    private(set) var emailError: String?
    private(set) var codeError: String?
    private(set) var isSending = false
    private(set) var isSigningIn = false
    /// focus 由模型要求（出错了、发出了验证码），也由界面回写（用户点了某个输入框）。
    var focus: Field?

    private let auth: AuthStore
    private let now: @MainActor () -> Date

    /// init 的 `now` 是冷却倒计时看的此刻，测试里换成手动推进的时间。
    init(auth: AuthStore, now: @escaping @MainActor () -> Date = { Date() }) {
        self.auth = auth
        self.now = now
    }

    // MARK: 读

    /// asked 表示当前这个邮箱要过验证码；之后冷却过了也一直是真。
    var asked: Bool { auth.cooldown.asked(for: email) }

    /// codeHint 是验证码输入框下面的提示，要过之后才有。
    var codeHint: String? { auth.cooldown.hint(for: email) }

    /// isWaiting 表示还在冷却，不能再要。
    func isWaiting(at date: Date) -> Bool { auth.cooldown.isWaiting(for: email, at: date) }

    /// sendLabel 是「发送验证码」按钮上的字：冷却中写剩几秒，要过之后写「重新发送」。
    func sendLabel(at date: Date) -> String { auth.cooldown.sendLabel(for: email, at: date) }

    // MARK: 输入

    /// updateEmail 记下邮箱；重新输入就是开始改正，旧的错误撤掉。
    func updateEmail(_ text: String) {
        email = text
        emailError = nil
    }

    /// updateCode 记下验证码：只留数字、最多 6 位，粘贴时带进来的空格与横线顺手去掉。
    func updateCode(_ text: String) {
        code = LoginRules.normalizedCode(text)
        codeError = nil
    }

    // MARK: 动作

    /// sendCode 让服务器把验证码发到邮箱。成功后焦点去验证码框；失败把服务器的原话挂在邮箱上。
    func sendCode() async {
        guard !isSending, !isSigningIn, !isWaiting(at: now()) else { return }
        clearComplaints()
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            emailError = LoginRules.emailRequired
            focus = .email
            return
        }
        isSending = true
        let message = await auth.sendCode(to: address)
        isSending = false
        if let message {
            emailError = Self.describe(message)
        } else {
            focus = .code
        }
    }

    /// submit 是回车与「登录」按钮。回车是「下一步」：还没要过验证码、也没填验证码时，它就是去要一个，而不是抱怨验证码空着。
    /// 登录成功后不放开按钮：界面马上就要离开，这时再按一次，只是拿用过的验证码去换一次必败的登录。
    func submit() async {
        guard !isSigningIn, !isSending else { return }
        if code.isEmpty, !asked {
            await sendCode()
            return
        }
        clearComplaints()
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            emailError = LoginRules.emailRequired
            focus = .email
            return
        }
        guard !code.isEmpty else {
            codeError = LoginRules.codeRequired
            focus = .code
            return
        }
        isSigningIn = true
        if let message = await auth.signIn(email: address, code: code) {
            codeError = Self.describe(message)
            isSigningIn = false
            focus = .code
        }
    }

    private func clearComplaints() {
        emailError = nil
        codeError = nil
    }

    /// describe 把状态机交回来的话换成界面上该说的：登录途中门禁令牌失效时，状态机已经重新建立了连接，
    /// 这时再对用户说「请先登录」，就是在登录界面上叫他先登录。
    private static func describe(_ message: String) -> String {
        message == Messages.gateRefused ? AuthMessages.gateRenewed : message
    }
}
