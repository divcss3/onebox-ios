import OneBoxDesign
import SwiftUI

/// AgentComposerView 是贴在页面底部的输入条，对应 Web 的 `Composer.vue` 与 `AgentView.vue` 里的「允许修改文件」：
/// 一块不透明的 `surface` 底（不用玻璃：它承载输入，不是导航层），靠发丝边与卡片阴影和画布分开，输入框聚焦时外圈有一圈焦点环；
/// 上面是暂时不能发的原因，中间是输入框，底下是「允许修改文件」开关和发送（回合在跑时换成停止）。
/// 草稿存在 `AgentComposerModel` 里：切换会话、发送失败时写好的字都留着。
struct AgentComposerView: View {
    @Bindable var model: AgentPageModel

    @FocusState private var focused: Bool
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize

    private var running: Bool { model.session.running }
    private var blocked: String { model.blockedReason }

    var body: some View {
        @Bindable var composer = model.composer
        VStack(alignment: .leading, spacing: 10) {
            if !blocked.isEmpty {
                Text(blocked)
                    .font(.subheadline)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("agent.composer.blocked")
            }
            TextField(AgentMessages.composerPlaceholder, text: $composer.text, axis: .vertical)
                .font(.body)
                .foregroundStyle(.ink)
                // 无障碍字号下一行字就很高，再留两行会把对话挤得没地方看。
                .lineLimit(typeSize.isAccessibilitySize ? 1...6 : 2...6)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .onChange(of: composer.text) { composer.clamp() }
                .accessibilityLabel(AgentMessages.composerLabel)
                .accessibilityIdentifier("agent.composer.input")
            controls
            // 状态写成字：颜色（开着时是橙色）不能是唯一的提示。
            Text(model.allowWrite ? AgentMessages.allowWriteOn : AgentMessages.allowWriteOff)
                .font(.caption)
                .foregroundStyle(model.allowWrite ? Token.warning : Token.inkSoft)
                .accessibilityIdentifier("agent.composer.access")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card))
        .overlay {
            // 焦点环画在整块上：3 pt、两成不透明，画在边的外侧。
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Token.accent.opacity(0.2), lineWidth: 3)
                .padding(-3)
                .opacity(focused ? 1 : 0)
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1 / displayScale)
                .allowsHitTesting(false)
        }
        .elevation(Shadow.card)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.composer")
    }

    /// controls 是输入框下面的一行：开关在左，发送在右；字号放大后一行放不下，竖着排。
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                writeToggle
                Spacer(minLength: 8)
                action
            }
            VStack(alignment: .leading, spacing: 8) {
                writeToggle
                action
            }
        }
    }

    private var writeToggle: some View {
        Toggle(isOn: $model.allowWrite) {
            Text(AgentMessages.allowWrite)
                .font(.subheadline)
                .foregroundStyle(.ink)
        }
        .tint(Token.accent)
        .fixedSize(horizontal: true, vertical: false)
        .frame(minHeight: Metrics.minTapTarget)
        .accessibilityIdentifier("agent.composer.allowWrite")
    }

    /// action 在回合跑着时是「停止」，否则是「发送」：它们是两个不同的按钮，按着发送的人不会一下子点到停止。
    @ViewBuilder private var action: some View {
        if running {
            OneBoxButton(
                AgentMessages.stop, systemImage: "stop.fill", variant: .secondary, size: .small,
                isLoading: model.composer.stopping
            ) {
                Task { await model.composer.halt { await model.stop() } }
            }
            .accessibilityIdentifier("agent.composer.stop")
        } else {
            OneBoxButton(
                AgentMessages.send, systemImage: "arrow.up", variant: .primary, size: .small,
                isLoading: model.composer.sending
            ) {
                send()
            }
            .disabled(!model.composer.canSend(running: running, blocked: blocked))
            // 外接键盘：⌘ + 回车发送；回车留给换行。
            .keyboardShortcut(.return, modifiers: .command)
            .accessibilityIdentifier("agent.composer.send")
        }
    }

    private func send() {
        Task {
            let sent = await model.composer.send(running: running, blocked: blocked) { await model.submit($0) }
            // 发完保持在输入框里，接着写下一句（键盘也不必收起再升起）。
            if sent { focused = true }
        }
    }
}
