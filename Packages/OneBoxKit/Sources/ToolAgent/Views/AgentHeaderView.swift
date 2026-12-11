import OneBoxDesign
import SwiftUI

/// AgentHeaderView 是页面内容顶上的一条紧凑的头：会话的名字、OpenRouter 的会话再标一个小标签，和打开会话列表的按钮。
/// 左上角归外壳的顶栏，所以这条头放在内容里。
struct AgentHeaderView: View {
    let title: String
    /// provider 只有看已有会话时才给；DeepSeek 是常态，不特意标出，只标 OpenRouter（它不记账，行为不同）。
    let provider: AgentProvider?
    let openThreads: @MainActor () -> Void

    var body: some View {
        // 字号放大后横着放不下，改成竖着排：按钮在名字下面。
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                heading(lineLimit: 1)
                Spacer(minLength: 8)
                threadsButton
            }
            VStack(alignment: .leading, spacing: 8) {
                heading(lineLimit: 3)
                threadsButton
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.header")
    }

    private func heading(lineLimit: Int) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.ink)
                .lineLimit(lineLimit)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("agent.title")
            if provider == .openrouter {
                Text(AgentMessages.openRouter)
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Token.shade.opacity(0.06), in: .capsule)
                    .accessibilityIdentifier("agent.provider")
            }
        }
    }

    private var threadsButton: some View {
        OneBoxButton(AgentMessages.threadsTitle, systemImage: "list.bullet", variant: .secondary, size: .small) {
            openThreads()
        }
        .accessibilityIdentifier("agent.threads.open")
    }
}
