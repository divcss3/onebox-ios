import OneBoxDesign
import SwiftUI

/// AgentIntroView 是写新会话时模型服务商的选择；一个会话从头到尾用同一家，开始后不能换。
struct AgentIntroView: View {
    let model: AgentPageModel

    var body: some View {
        GroupedSection(AgentMessages.providerLabel, footer: AgentMessages.providerHint) {
            SegmentedChoice(
                label: AgentMessages.providerLabel, options: [AgentProvider.openrouter, .deepseek],
                selection: Binding(get: { model.provider }, set: { model.choose(provider: $0) }),
                title: AgentPresentation.providerName, identifier: "agent.provider.choice"
            )
            .padding(Spacing.md)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.introCard")
    }
}
