import OneBoxCore
import OneBoxDesign
import SwiftUI

/// AppRoot 是 App 的根视图：按认证流程的 `phase` 决定显示什么——启动画面、连接、登录、「连不上」，或者登录之后的外壳。
/// 阶段的切换由 `AuthStore` 一手包办，这里只负责把每个阶段画出来。
public struct AppRoot: View {
    private let auth: AuthStore
    private let tools: [ToolDescriptor]
    private let layout: ShellLayout
    private let appVersion: String
    private let openToolID: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// init 的 `openToolID` 只给调试与界面测试用（`-OneBoxOpenTool`），生产装配不传。
    public init(
        auth: AuthStore, tools: [ToolDescriptor], layout: ShellLayout, appVersion: String, openToolID: String? = nil
    ) {
        self.auth = auth
        self.tools = tools
        self.layout = layout
        self.appVersion = appVersion
        self.openToolID = openToolID
    }

    public var body: some View {
        content
            // 画布色铺满：阶段之间淡入淡出时，不会在换手的一瞬露出别的底色。
            .background(Token.canvas.ignoresSafeArea())
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: auth.phase)
            .task { await auth.start() }
    }

    @ViewBuilder private var content: some View {
        switch auth.phase {
        case .launching:
            LaunchView()
        case .needsKnock:
            ConnectView(auth: auth)
        case .needsLogin:
            LoginView(auth: auth)
        case .unreachable(let message):
            UnreachableView(
                message: message, host: auth.server?.host, retry: { await auth.retry() },
                restartKnock: { auth.restartKnock() })
        case .ready(let identity):
            if let api = auth.api, let server = auth.server {
                ShellView(
                    identity: identity, tools: tools, layout: layout, openToolID: openToolID, api: api,
                    server: ServerInfo(address: server), appVersion: appVersion,
                    logout: { await auth.signOut() }
                )
                // 换了人就是另一个外壳：上一个人的读数、提示与缓存都不能留下。
                .id(identity)
            }
        }
    }
}
