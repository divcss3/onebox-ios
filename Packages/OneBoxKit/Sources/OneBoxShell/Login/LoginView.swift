import OneBoxCore
import OneBoxDesign
import SwiftUI

/// LoginView 是登录界面：邮箱要验证码，再填验证码登录。文案、校验与冷却的规则都来自 `LoginModel` 与 `LoginRules`，
/// 与 Web 的 `LoginView.vue` 逐项对应。没有密码，也没有任何遮成圆点的输入框（根目录红线 13）。
struct LoginView: View {
    @State private var model: LoginModel
    /// asksBeforeSwitching 是「换服务器」的确认：它会忘掉这台服务器的口令。
    @State private var asksBeforeSwitching = false

    private let auth: AuthStore

    init(auth: AuthStore) {
        self.auth = auth
        _model = State(wrappedValue: LoginModel(auth: auth))
    }

    var body: some View {
        AuthScreen {
            VStack(alignment: .leading, spacing: 24) {
                header
                OneBoxCard {
                    VStack(alignment: .leading, spacing: 16) {
                        emailField
                        codeField
                        OneBoxButton("登录", isLoading: model.isSigningIn, fullWidth: true) { submit() }
                            .accessibilityIdentifier("login.submit")
                    }
                }
                OneBoxButton("换服务器", variant: .plain) { asksBeforeSwitching = true }
                    .accessibilityIdentifier("login.switch")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("login")
        .alert("换一台服务器？", isPresented: $asksBeforeSwitching) {
            Button("换服务器", role: .destructive) { auth.forgetServer() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("这台服务器的口令会从本机删除，之后要重新粘贴敲门链接才能再连。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuthHeader(title: "登录", message: "用邮箱验证码登录。", identifier: "login")
            if let host = auth.server?.host {
                Label(host, systemImage: "server.rack")
                    .font(Typography.rowTitle)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("login.host")
            }
        }
    }

    private var emailField: some View {
        OneBoxTextField(
            "邮箱", text: Binding(get: { model.email }, set: { model.updateEmail($0) }), placeholder: "you@example.com",
            error: model.emailError, keyboard: .emailAddress, contentType: .emailAddress, submitLabel: .next,
            identifier: "login.email", focus: focus(.email), onSubmit: submit)
    }

    private var codeField: some View {
        OneBoxTextField(
            "验证码", text: Binding(get: { model.code }, set: { model.updateCode($0) }),
            placeholder: "\(LoginRules.codeLength) 位数字", hint: model.codeHint, error: model.codeError,
            keyboard: .numberPad, contentType: .oneTimeCode, submitLabel: .go, maxLength: LoginRules.codeLength,
            identifier: "login.code", focus: focus(.code), onSubmit: submit
        ) {
            // 倒计时按截止时刻算、每秒重画一次标签；页面在后台时系统会放慢这个计时，截止时刻不受影响。
            TimelineView(.periodic(from: .now, by: 1)) { context in
                OneBoxButton(
                    model.sendLabel(at: context.date), variant: .plain, size: .small, isLoading: model.isSending
                ) {
                    Task { await model.sendCode() }
                }
                .disabled(model.isWaiting(at: context.date))
                .accessibilityIdentifier("login.send")
            }
        }
    }

    /// focus 把模型里「焦点该在哪个框」接到输入框上：模型要求时输入框得到焦点，用户点进别处时模型也跟着变。
    private func focus(_ field: LoginModel.Field) -> Binding<Bool> {
        Binding(
            get: { model.focus == field },
            set: { focused in
                if focused {
                    model.focus = field
                } else if model.focus == field {
                    model.focus = nil
                }
            })
    }

    private func submit() {
        Task { await model.submit() }
    }
}
