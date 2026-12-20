import OneBoxDesign
import SwiftUI

/// AgentUsageView 是对话下面的用量摘要，对应 Web 的 `UsageSummary.vue`：小字，数字等宽。
/// 一行放不下就折行（本会话的 Token、缓存命中各是一段，整段不拆开）。
struct AgentUsageView: View {
    let summary: AgentUsageSummary

    var body: some View {
        WrapLayout(spacing: Spacing.md, lineSpacing: Spacing.xs) {
            ForEach(summary.figures, id: \.id) { figure($0) }
        }
        .font(Typography.caption)
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.usage")
    }

    private func figure(_ segment: AgentUsageSummary.Segment) -> some View {
        Text(segment.text)
            .foregroundStyle(segment.isWarning ? Token.warning : Token.inkSoft)
            .accessibilityIdentifier("agent.usage.\(segment.id)")
    }
}
