import OneBoxDesign
import SwiftUI

/// AgentTitleView 是导航栏正中的标题：会话的名字，OpenRouter 的会话在名字下面再标一个小字。
/// 名字太长时在导航栏给它的宽度里截断成一行（两边有操作图标，它不会被挤到别处）。
struct AgentTitleView: View {
    let title: String
    /// provider 只有看已有会话时才给；DeepSeek 是常态，不特意标出，只标 OpenRouter（它不记账，行为不同）。
    let provider: AgentProvider?

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("agent.title")
            if provider == .openrouter {
                Text(AgentMessages.openRouter)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .accessibilityIdentifier("agent.provider")
            }
        }
    }
}
