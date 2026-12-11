import OneBoxDesign
import SwiftUI

/// AgentConversationView 是看已有会话时的对话区，对应 Web 的 `ChatLog.vue` 的内容部分：加载中、读不出来（可重试）、会话已经不在了、
/// 或回合一个接一个往下排。「跟着最新的内容往下走」是整页滚动的事，在 `AgentPage` 里。
struct AgentConversationView: View {
    let model: AgentPageModel

    private var session: AgentSessionModel { model.session }

    var body: some View {
        switch session.phase {
        case .idle, .loading:
            // 点下会话到开始取快照之间也是 `idle`，同样显示加载中，不闪一个空白。
            Text(AgentMessages.loading)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .accessibilityIdentifier("agent.conversation.loading")
        case .failed:
            AgentFailureBox(text: session.failure, identifier: "agent.conversation.failure", tone: Token.inkSoft) {
                OneBoxButton(AgentMessages.retry, variant: .secondary, size: .small) { model.reopen() }
                    .accessibilityIdentifier("agent.conversation.retry")
            }
        case .gone:
            AgentFailureBox(text: session.failure, identifier: "agent.conversation.gone", tone: Token.inkSoft) {
                OneBoxButton(AgentMessages.newThreadInstead, variant: .secondary, size: .small) { model.startNew() }
                    .accessibilityIdentifier("agent.conversation.leave")
            }
        case .ready:
            ready
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 32) {
            if session.hasOlder {
                olderButton
            }
            if session.turns.isEmpty {
                Text(AgentMessages.emptyThread)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .accessibilityIdentifier("agent.conversation.empty")
            } else {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(session.turns) { turn in
                        AgentTurnView(turn: turn, usage: session.usage.turns[turn.id]).equatable()
                    }
                }
                .scrollTargetLayout()
            }
            if session.link == .reconnecting {
                Text(AgentMessages.reconnecting)
                    .font(.subheadline)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("agent.conversation.reconnecting")
            }
        }
    }

    private var olderButton: some View {
        VStack(spacing: 8) {
            OneBoxButton(
                AgentMessages.olderMessages, variant: .secondary, size: .small, isLoading: session.loadingOlder
            ) {
                Task { await session.loadOlder() }
            }
            .accessibilityIdentifier("agent.conversation.older")
            if !session.olderError.isEmpty {
                Text(session.olderError)
                    .font(.subheadline)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("agent.conversation.olderError")
            }
        }
        .frame(maxWidth: .infinity)
    }
}
