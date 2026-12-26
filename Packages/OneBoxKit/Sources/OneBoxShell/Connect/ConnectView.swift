import OneBoxCore
import OneBoxDesign
import SwiftUI
import UIKit

/// ConnectView 是连接界面：粘贴管理员给的「敲门链接」（或者分开手填服务器地址与口令），连上服务器。
/// 输入的值直接显示、不遮成圆点（根目录红线 13）；连接成功后输入立刻清空，之后界面上只剩服务器的主机名。
struct ConnectView: View {
    @State private var model: ConnectModel

    init(auth: AuthStore) {
        _model = State(wrappedValue: ConnectModel(auth: auth))
    }

    var body: some View {
        AuthScreen {
            VStack(alignment: .leading, spacing: 24) {
                AuthHeader(title: "连接 OneBox", message: headerMessage, identifier: "connect")
                OneBoxCard {
                    VStack(alignment: .leading, spacing: 16) {
                        fields
                        if let notice = model.notice {
                            InlineAlert(message: notice)
                        }
                        OneBoxButton("连接", isLoading: model.isConnecting, fullWidth: true) { connect() }
                            .accessibilityIdentifier("connect.submit")
                    }
                }
                OneBoxButton(modeSwitchTitle, variant: .plain) { model.switchMode() }
                    .accessibilityIdentifier("connect.mode")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("connect")
    }

    @ViewBuilder private var fields: some View {
        switch model.mode {
        case .link:
            OneBoxTextField(
                "敲门链接", text: binding(\.link, model.updateLink), placeholder: "https://你的域名/口令",
                hint: "形如 https://你的域名/口令，由管理员发给你。", error: model.linkError, keyboard: .URL,
                contentType: .URL, submitLabel: .go, identifier: "connect.link", onSubmit: connect
            ) {
                OneBoxButton("粘贴", variant: .plain, size: .small) { paste() }
                    .accessibilityIdentifier("connect.paste")
            }
        case .manual:
            OneBoxTextField(
                "服务器地址", text: binding(\.serverText, model.updateServer), placeholder: "https://你的域名",
                error: model.serverError, keyboard: .URL, contentType: .URL, submitLabel: .next,
                identifier: "connect.server")
            OneBoxTextField(
                "口令", text: binding(\.secretText, model.updateSecret),
                placeholder: "\(GateSecret.length) 位字母、数字、下划线或短横线",
                error: model.secretError, submitLabel: .go, identifier: "connect.secret", onSubmit: connect)
        }
    }

    private var headerMessage: String {
        model.mode == .link
            ? "粘贴管理员发给你的敲门链接，连接你的 OneBox 服务器。" : "填写你的 OneBox 服务器地址，和管理员发给你的口令。"
    }

    private var modeSwitchTitle: String {
        model.mode == .link ? "改为手动填写服务器地址与口令" : "改为粘贴敲门链接"
    }

    private func binding(
        _ keyPath: KeyPath<ConnectModel, String>, _ update: @escaping @MainActor @Sendable (String) -> Void
    ) -> Binding<
        String
    > {
        Binding(get: { model[keyPath: keyPath] }, set: { update($0) })
    }

    private func connect() {
        Task { await model.connect() }
    }

    /// paste 读剪贴板里的文字填进链接框。剪贴板里不是文字就什么也不做；链接对不对由「连接」时再校验。
    private func paste() {
        if let text = UIPasteboard.general.string { model.updateLink(text) }
    }
}
