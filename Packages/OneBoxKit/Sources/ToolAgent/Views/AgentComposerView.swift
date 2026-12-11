import OneBoxDesign
import SwiftUI

/// AgentComposerView 是贴在页面底部的输入条，对应 Web 的 `Composer.vue` 与 `AgentView.vue` 里的「允许修改文件」：
/// 一块不透明的 `surface` 底（不用玻璃：它承载输入，不是导航层），靠发丝边与卡片阴影和画布分开。
/// 上半是输入框，右下角一个圆钮：发送（回合在跑时换成停止）；发丝线下面是一行「允许修改文件」，左边写着现在的权限，右边是开关。
/// 暂时不能发的原因写在输入框上面。草稿存在 `AgentComposerModel` 里：切换会话、发送失败时写好的字都留着。
struct AgentComposerView: View {
    @Bindable var model: AgentPageModel

    @FocusState private var focused: Bool
    @State private var sentCount = 0
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize

    private var running: Bool { model.session.running }
    private var blocked: String { model.blockedReason }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !blocked.isEmpty {
                Text(blocked)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.warning)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.md)
                    .accessibilityIdentifier("agent.composer.blocked")
            }
            inputRow
            Rectangle()
                .fill(Token.line)
                .frame(height: 1 / displayScale)
                .padding(.leading, Spacing.lg)
                .accessibilityHidden(true)
            writeRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1 / displayScale)
                .allowsHitTesting(false)
        }
        .elevation(Shadow.card)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        // 发出去了给一下轻触觉；没发出去（被拒绝）时没有这一下，Toast 会说原因。
        .haptic(.light, trigger: sentCount)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.composer")
    }

    /// inputRow 是输入框加右边的圆钮；输入框长高时圆钮留在最下面，和输入的最后一行对齐。
    @ViewBuilder private var inputRow: some View {
        @Bindable var composer = model.composer
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            TextField(AgentMessages.composerPlaceholder, text: $composer.text, axis: .vertical)
                .font(Typography.rowTitle)
                .foregroundStyle(.ink)
                // 无障碍字号下一行字就很高，再留两行会把对话挤得没地方看。
                .lineLimit(typeSize.isAccessibilitySize ? 1...6 : 2...6)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .onChange(of: composer.text) { composer.clamp() }
                .padding(.vertical, Spacing.md)
                .accessibilityLabel(AgentMessages.composerLabel)
                .accessibilityIdentifier("agent.composer.input")
            action
                .padding(.bottom, Spacing.xs)
        }
        .padding(.leading, Spacing.lg)
        .padding(.trailing, Spacing.sm)
    }

    /// writeRow 是「允许修改文件」一行：权限写成字（颜色不能是唯一的提示，开着时是橙色），开关在右。
    /// 字号放大后一行放不下，开关换到文字下面。
    private var writeRow: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        return layout {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(AgentMessages.allowWrite)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.ink)
                Text(model.allowWrite ? AgentMessages.allowWriteOn : AgentMessages.allowWriteOff)
                    .font(Typography.caption)
                    .foregroundStyle(model.allowWrite ? Token.warning : Token.inkSoft)
                    .accessibilityIdentifier("agent.composer.access")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(AgentMessages.allowWrite, isOn: $model.allowWrite)
                .labelsHidden()
                .tint(Token.accent)
                .accessibilityIdentifier("agent.composer.allowWrite")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.minTapTarget)
    }

    /// action 在回合跑着时是「停止」，否则是「发送」：它们是两个不同的按钮，按着发送的人不会一下子点到停止。
    @ViewBuilder private var action: some View {
        if running {
            ComposerCircleButton(
                AgentMessages.stop, systemImage: "stop.fill", isProminent: false, isLoading: model.composer.stopping
            ) {
                Task { await model.composer.halt { await model.stop() } }
            }
            .accessibilityIdentifier("agent.composer.stop")
        } else {
            ComposerCircleButton(
                AgentMessages.send, systemImage: "arrow.up", isProminent: true, isLoading: model.composer.sending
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
            if sent {
                sentCount += 1
                focused = true
            }
        }
    }
}

/// ComposerCircleButton 是输入框右边的圆钮：只画图标，名字写在无障碍标签里，点击范围不小于 44 pt。
/// 发送是强调色的实心圆，停止是淡底圆（它不是主要动作，但回合在跑时要一眼找得到）；正在处理时图标换成转圈符号，按钮暂时点不了。
/// 用系统的圆形按钮样式：禁用时系统自己把它变灰。
private struct ComposerCircleButton: View {
    private let title: String
    private let systemImage: String
    private let isProminent: Bool
    private let isLoading: Bool
    private let action: @MainActor () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        _ title: String, systemImage: String, isProminent: Bool, isLoading: Bool,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isProminent = isProminent
        self.isLoading = isLoading
        self.action = action
    }

    var body: some View {
        styled
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .disabled(isLoading)
            .accessibilityLabel(title)
            .accessibilityValue(isLoading ? "正在处理" : "")
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: isLoading ? "progress.indicator" : systemImage)
                .font(.body.weight(.semibold))
                .symbolEffect(.variableColor.iterative, isActive: isLoading && !reduceMotion)
        }
    }

    @ViewBuilder private var styled: some View {
        if isProminent {
            button.buttonStyle(.borderedProminent).tint(Token.accent)
        } else {
            button.buttonStyle(.bordered).tint(Token.link)
        }
    }
}
