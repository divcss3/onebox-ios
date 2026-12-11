import OneBoxDesign
import SwiftUI

/// AgentIntroView 是写新会话时顶上的说明：Codex 能做什么、默认只读、工作目录，和模型服务商的选择。
/// 服务商只在这里选：一个会话从头到尾用同一家，开始后不能换。
struct AgentIntroView: View {
    let model: AgentPageModel

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(AgentMessages.intro)
                    .font(.body)
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("agent.intro")
                Text(sandboxNote)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("agent.intro.sandbox")
                VStack(alignment: .leading, spacing: 8) {
                    Text(AgentMessages.providerLabel)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .accessibilityHidden(true)
                    SegmentedChoice(
                        label: AgentMessages.providerLabel, options: [AgentProvider.openrouter, .deepseek],
                        selection: Binding(get: { model.provider }, set: { model.choose(provider: $0) }),
                        title: AgentPresentation.providerName, identifier: "agent.provider.choice")
                    Text(AgentMessages.providerHint)
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("agent.provider.hint")
                }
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
