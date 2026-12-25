import OneBoxDesign
import SwiftUI

/// UnreachableView 是「连不上」的整屏提示：网络错误、超时、被限流、服务器出错时（凭据一个都没清），告诉用户原因，
/// 给两条路：`重试`（原样再来一遍），或 `重新敲门`（去连接界面换一条链接）。
struct UnreachableView: View {
    let message: String
    /// host 是要连的服务器的主机名；还没有服务器（不应发生）就不写。
    let host: String?
    let retry: @MainActor () async -> Void
    let restartKnock: @MainActor () -> Void

    var body: some View {
        AuthScreen {
            VStack(alignment: .leading, spacing: 24) {
                AuthHeader(title: "连不上服务器", message: message, identifier: "unreachable")
                if let host {
                    Label(host, systemImage: "server.rack")
                        .font(Typography.rowTitle)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("unreachable.host")
                }
                VStack(spacing: 12) {
                    OneBoxButton("重试", systemImage: "arrow.clockwise", fullWidth: true) {
                        Task { await retry() }
                    }
                    .accessibilityIdentifier("unreachable.retry")
                    OneBoxButton("重新敲门", variant: .secondary, fullWidth: true) { restartKnock() }
                        .accessibilityIdentifier("unreachable.knock")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("unreachable")
    }
}
