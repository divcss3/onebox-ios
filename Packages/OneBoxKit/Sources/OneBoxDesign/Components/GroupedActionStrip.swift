import SwiftUI

/// GroupedAction 是 `GroupedActionStrip` 里的一格操作：一个按钮，图标可选，可以是危险色、加粗的确认态、转圈或置灰。
public struct GroupedAction: Identifiable {
    public enum Tone: Sendable {
        case accent
        case danger
    }

    /// id 同时是这一格的无障碍标识符，界面测试靠它找。
    public let id: String
    let title: String
    let systemImage: String?
    let tone: Tone
    let isEmphasized: Bool
    let isLoading: Bool
    let isEnabled: Bool
    let accessibilityLabel: String?
    let action: @MainActor () -> Void

    /// init 的 `isEmphasized` 给「确认」这一步加粗，让两步操作的第二步比第一步醒目；
    /// `accessibilityLabel` 默认就是标题，卡片上有同样标题的几格时写明是针对谁的（「删除粤 B11111」）。
    public init(
        id: String, title: String, systemImage: String? = nil, tone: Tone = .accent, isEmphasized: Bool = false,
        isLoading: Bool = false, isEnabled: Bool = true, accessibilityLabel: String? = nil,
        action: @escaping @MainActor () -> Void
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.isEmphasized = isEmphasized
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }
}

/// GroupedActionStrip 是分组底部的一排操作：一行里等宽的几格（格间一条竖的发丝线），整格都能点。
/// 一行放不下（字号大、格子多）时改成各占一行，由它自己画行间的线；它在 `GroupedSection` 里只算一行，
/// 与上面的内容之间的发丝线由分组画。
public struct GroupedActionStrip: View {
    private let actions: [GroupedAction]

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var displayScale
    /// iconWidth 是各占一行时图标那一列的宽度，跟着字号放大：固定宽度的话大字号下图标比这一列宽，会溢出到卡片的内边距里。
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28

    public init(_ actions: [GroupedAction]) {
        self.actions = actions
    }

    public var body: some View {
        if typeSize.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                strip
                stacked
            }
        }
    }

    // MARK: 一行

    private var strip: some View {
        HStack(spacing: 0) {
            ForEach(actions) { action in
                if action.id != actions.first?.id {
                    cellSeparator
                }
                cell(action)
            }
        }
    }

    /// cell 是一格：图标加字，整格都能点；不可点时变淡（自定义的按钮样式系统不会替我们变淡）。
    /// 字按自己的宽度排、不折行：一行放不下时由 `ViewThatFits` 换成各占一行的排法。
    private func cell(_ action: GroupedAction) -> some View {
        button(action) {
            HStack(spacing: Spacing.xs) {
                symbol(of: action)
                title(of: action)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
    }

    /// cellSeparator 是格与格之间一条竖的发丝线，上下各缩进一点，不顶到行的边。
    private var cellSeparator: some View {
        Rectangle()
            .fill(Token.line)
            .frame(width: 1 / displayScale)
            .padding(.vertical, Spacing.sm)
            .accessibilityHidden(true)
    }

    // MARK: 各占一行

    private var stacked: some View {
        VStack(spacing: 0) {
            ForEach(actions) { action in
                if action.id != actions.first?.id {
                    rowSeparator
                }
                row(action)
            }
        }
    }

    /// reservesIconColumn 为真时，各占一行的每一行都留出图标那一列（没有图标的行留空），字对得齐。
    private var reservesIconColumn: Bool {
        actions.contains { $0.systemImage != nil || $0.isLoading }
    }

    private func row(_ action: GroupedAction) -> some View {
        button(action) {
            HStack(spacing: Spacing.md) {
                if reservesIconColumn {
                    ZStack { symbol(of: action) }
                        .frame(width: iconWidth)
                }
                title(of: action)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        }
    }

    private var rowSeparator: some View {
        Rectangle()
            .fill(Token.line)
            .frame(height: 1 / displayScale)
            .padding(.leading, Spacing.lg)
            .accessibilityHidden(true)
    }

    // MARK: 共用

    private func button<Label: View>(_ action: GroupedAction, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action.action) {
            label()
                .font(Typography.rowTitle)
                .foregroundStyle(action.tone == .danger ? Token.danger : Token.link)
        }
        .buttonStyle(.groupedRow)
        .disabled(!action.isEnabled || action.isLoading)
        .opacity(action.isEnabled && !action.isLoading ? 1 : 0.5)
        .accessibilityLabel(action.accessibilityLabel ?? action.title)
        .accessibilityValue(action.isLoading ? "正在处理" : "")
        .accessibilityIdentifier(action.id)
    }

    @ViewBuilder private func symbol(of action: GroupedAction) -> some View {
        if action.isLoading {
            ProgressView()
                .accessibilityHidden(true)
        } else if let systemImage = action.systemImage {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
        }
    }

    private func title(of action: GroupedAction) -> some View {
        Text(action.title)
            .fontWeight(action.isEmphasized ? .semibold : .regular)
    }
}
