import OneBoxDesign
import SwiftUI

/// AgentBannerView 是 Codex 服务有问题时页面顶上的一条说明：标题、该去哪里查，和一个「重新检查」。
struct AgentBannerView: View {
    let banner: AgentBanner
    let recheck: @MainActor () -> Void

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(banner.heading)
                    .font(.headline)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(banner.text)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                OneBoxButton(AgentMessages.recheck, variant: .secondary, size: .small, action: recheck)
                    .accessibilityIdentifier("agent.banner.recheck")
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.banner")
    }
}
