import OneBoxDesign
import SwiftUI

/// AgentIntroView 是写新会话时顶上的说明：Codex 能做什么、默认只读、工作目录，和模型服务商的选择。
/// 服务商只在这里选：一个会话从头到尾用同一家，开始后不能换；这句话是那一组下面的脚注。
struct AgentIntroView: View {
    let model: AgentPageModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            OneBoxCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text(AgentMessages.intro)
                        .font(Typography.rowTitle)
                        .foregroundStyle(.ink)
                        .accessibilityIdentifier("agent.intro")
                    Text(sandboxNote)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("agent.intro.sandbox")
                }
            }
            GroupedSection(AgentMessages.providerLabel, footer: AgentMessages.providerHint) {
                SegmentedChoice(
                    label: AgentMessages.providerLabel, options: [AgentProvider.openrouter, .deepseek],
                    selection: Binding(get: { model.provider }, set: { model.choose(provider: $0) }),
                    title: AgentPresentation.providerName, identifier: "agent.provider.choice"
                )
                .padding(Spacing.md)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.introCard")
    }

    /// sandboxNote 是沙箱的说明；管理员设了工作目录就接上一句。
    private var sandboxNote: String {
        guard let workdir = model.status.status?.workdir, !workdir.isEmpty else { return AgentMessages.introSandbox }
        return AgentMessages.introSandbox + AgentMessages.workdir(workdir)
    }
}
