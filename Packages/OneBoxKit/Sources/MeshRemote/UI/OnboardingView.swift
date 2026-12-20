import SwiftUI
import UIKit

/// One first-run card. `imageName` is an asset-catalog screenshot; until that
/// screenshot is added the card falls back to `symbol`, so the flow always looks
/// intentional rather than showing an empty frame.
struct OnboardingPage: Identifiable {
    let id: String
    let imageName: String
    let symbol: String
    let title: String
    let message: String

    init(imageName: String, symbol: String, title: String, message: String) {
        self.id = imageName
        self.imageName = imageName
        self.symbol = symbol
        self.title = title
        self.message = message
    }

    /// The walkthrough, in the order a new user actually does it.
    static let all: [OnboardingPage] = [
        OnboardingPage(
            imageName: "OnboardWelcome",
            symbol: "macbook.and.iphone",
            title: "欢迎使用 MeshRemote",
            message: "管理你 MeshCentral 服务器上的设备——远程桌面、终端、SSH、文件和电源控制，全部都能在 iPhone 或 iPad 上完成。"
        ),
        OnboardingPage(
            imageName: "OnboardAddServer",
            symbol: "plus.circle",
            title: "添加服务器",
            message: "MeshRemote 会连接到你自己运行的 MeshCentral 服务器。在服务器页面点击 +，然后输入地址，例如 mesh.example.com。"
        ),
        OnboardingPage(
            imageName: "OnboardSignIn",
            symbol: "person.badge.key",
            title: "选择登录方式",
            message: "本地 MeshCentral 账户请选择“密码”，使用外部身份提供商的账户请选择“单点登录”。如果服务器要求双重验证，请填写验证码。"
        ),
        OnboardingPage(
            imageName: "OnboardStaySignedIn",
            symbol: "checkmark.shield",
            title: "保持登录",
            message: "开启后，下次无需再输入密码和双重验证码。凭据保存在 iOS 钥匙串中，你可以随时在 MeshCentral 中撤销访问权限。"
        ),
        OnboardingPage(
            imageName: "OnboardDevices",
            symbol: "display",
            title: "准备就绪",
            message: "连接后设备会立即显示出来。点击任意设备即可打开远程桌面、终端、SSH、文件，或发送电源命令。"
        )
    ]
}

/// Swipeable first-run walkthrough. Shown once, and re-openable from the
/// Servers screen and About.
struct OnboardingView: View {
    var pages: [OnboardingPage] = OnboardingPage.all
    let onFinish: () -> Void

    @State private var selection = 0
    @Environment(\.dismiss) private var dismiss

    private var isLastPage: Bool { selection >= pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header

            TabView(selection: $selection) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    card(page)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            footer
        }
        .background(Color(.systemGroupedBackground))
    }

    private var header: some View {
        HStack {
            Spacer()
            Button("跳过") { finish() }
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private func card(_ page: OnboardingPage) -> some View {
        VStack(spacing: 26) {
            Spacer(minLength: 8)

            artwork(page)

            VStack(spacing: 10) {
                Text(page.title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(page.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)

            Spacer(minLength: 34)
        }
    }

    /// The screenshot when present, otherwise a symbol placeholder.
    @ViewBuilder
    private func artwork(_ page: OnboardingPage) -> some View {
        if UIImage(named: page.imageName) != nil {
            Image(page.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 340, maxHeight: 400)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
                .accessibilityHidden(true)
        } else {
            Image(systemName: page.symbol)
                .font(.system(size: 74, weight: .light))
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: 340, minHeight: 220, maxHeight: 260)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20))
                .accessibilityHidden(true)
        }
    }

    private var footer: some View {
        VStack(spacing: 14) {
            Button {
                if isLastPage {
                    finish()
                } else {
                    withAnimation { selection += 1 }
                }
            } label: {
                Text(isLastPage ? "开始使用" : "下一步")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 28)
        .padding(.top, 8)
    }

    private func finish() {
        onFinish()
        dismiss()
    }
}
