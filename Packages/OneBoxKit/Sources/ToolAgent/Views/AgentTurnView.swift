import OneBoxDesign
import SwiftUI

/// AgentTurnView 画一个回合，对应 Web 的 `TurnView.vue`：这一轮的各个条目、回合还在跑时的「Agent 正在工作…」、已停止、出错的原话、本轮的用量。
struct AgentTurnView: View, Equatable {
    let turn: AgentTurn
    /// usage 是这一轮用掉的 Token 与估算的花费；还没有数字（或这一轮发生在记账之前）时为 nil。
    let usage: AgentUsageTotals?

    private var live: Bool { turn.status == .inProgress }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(Array(turn.items.enumerated()), id: \.element.id) { index, item in
                AgentItemView(item: item, live: live && index == turn.items.count - 1).equatable()
            }
            footer
            if let figures = AgentPresentation.turnUsage(usage) {
                Text(figures.joined(separator: " · "))
                    .font(Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("agent.turn.usage")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.turn.\(turn.id)")
    }

    @ViewBuilder private var footer: some View {
        if live {
            HStack(spacing: Spacing.sm) {
                RunningDot()
                Text(AgentMessages.working)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("agent.turn.working")
        } else if turn.status == .interrupted {
            Text(AgentMessages.stopped)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("agent.turn.stopped")
        } else if turn.status == .failed || turn.error != nil {
            AgentFailureBox(text: turn.error ?? AgentMessages.turnFailed, identifier: "agent.turn.failed")
        }
    }
}

/// AgentFailureBox 是一块带红边的提示：这一轮出错的原话（红字），或会话读不出来的原因（灰字，下面跟着重试之类的按钮）。
/// 颜色之外文字自己就说明了出了什么事。
struct AgentFailureBox<Actions: View>: View {
    let text: String
    let identifier: String
    let tone: Color
    private let actions: Actions

    @Environment(\.displayScale) private var displayScale

    init(text: String, identifier: String, tone: Color = Token.danger, @ViewBuilder actions: () -> Actions) {
        self.text = text
        self.identifier = identifier
        self.tone = tone
        self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(text)
                .font(Typography.rowDetail)
                .foregroundStyle(tone)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(identifier)
            actions
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Token.danger.opacity(0.04), in: .rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.danger.opacity(0.3), lineWidth: 1 / displayScale)
        }
        .accessibilityElement(children: .contain)
    }
}

extension AgentFailureBox where Actions == EmptyView {
    init(text: String, identifier: String, tone: Color = Token.danger) {
        self.init(text: text, identifier: identifier, tone: tone) { EmptyView() }
    }
}
