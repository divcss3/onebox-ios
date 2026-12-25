import OneBoxDesign
import SwiftUI

/// AgentBannerView 是 Codex 服务有问题时页面顶上的一块说明：警示图标、标题、该去哪里查，底下一行「重新检查」。
struct AgentBannerView: View {
    let banner: AgentBanner
    let recheck: @MainActor () -> Void

    var body: some View {
        GroupedSection {
            HStack(alignment: .top, spacing: Spacing.md) {
                icon
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(banner.heading)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(banner.text)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.lg)
            GroupedButtonRow(AgentMessages.recheck, systemImage: "arrow.clockwise", action: recheck)
                .accessibilityIdentifier("agent.banner.recheck")
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.banner")
    }

    private var icon: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(Typography.icon)
            .foregroundStyle(.warning)
            .accessibilityHidden(true)
    }
}
