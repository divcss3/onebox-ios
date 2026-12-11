import OneBoxDesign
import SwiftUI

/// AgentUsageView 是对话上方的用量摘要，对应 Web 的 `UsageSummary.vue`：小字，数字等宽。
/// 颜色之外文字自己就把意思说清了（「不足」「已用完」），所以警示色只是加强，不是唯一的信号。
struct AgentUsageView: View {
    let summary: AgentUsageSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if summary.isOpenRouter {
                openRouterLine
            } else {
                figuresLine
                ForEach(summary.notes, id: \.self) { note in
                    Text(note)
                        .foregroundStyle(Token.warning)
                        .accessibilityIdentifier("agent.usage.note")
                }
            }
        }
        .font(.caption)
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.usage")
    }

    /// openRouterLine 是「OpenRouter · 模型 · 今日剩余次数」一行：模型是谁，加上免费模型今天还能发几次。
    private var openRouterLine: some View {
        Text(openRouterText)
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("agent.usage.openrouter")
    }

    private var openRouterText: AttributedString {
        var text = AttributedString(summary.identity)
        guard let quota = summary.quota else { return text }
        var tail = AttributedString((summary.identity.isEmpty ? "" : " · ") + quota.text)
        if quota.isWarning { tail.foregroundColor = Token.warning }
        text.append(tail)
        return text
    }

    /// figuresLine 是 DeepSeek 的一行：本会话的 Token、缓存命中、预估金额，余额靠右；字号放大后一行放不下，竖着排。
    private var figuresLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                ForEach(summary.figures, id: \.id) { figure($0) }
                Spacer(minLength: 8)
                if let balance = summary.balance { figure(balance) }
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(summary.figures, id: \.id) { figure($0) }
                if let balance = summary.balance { figure(balance) }
            }
        }
    }

    private func figure(_ segment: AgentUsageSummary.Segment) -> some View {
        Text(segment.text)
            .foregroundStyle(segment.isWarning ? Token.warning : Token.inkSoft)
            .accessibilityIdentifier("agent.usage.\(segment.id)")
    }
}
