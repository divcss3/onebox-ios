import SwiftUI

/// GroupedSection 是页面里的一组：圆角容器（不透明的 `surface`，没有描边与阴影）里一行行内容，行与行之间一条发丝线，
/// 线从文字的左边起（`separatorInset`），小标题与脚注在容器外面，是系统「分组列表」的样子。
///
/// 内容是任意视图：每个直接子视图是一行，分隔线由它按行的个数插。行里要可点就用 `GroupedRowButtonStyle`。
/// 内容只有一个子视图（一块图表、一段读取状态）时就是一张没有分隔线的卡片。
public struct GroupedSection<Content: View>: View {
    private let header: String?
    private let footer: String?
    private let separatorInset: CGFloat
    private let content: Content

    public init(
        _ header: String? = nil, footer: String? = nil, separatorInset: CGFloat = Spacing.lg,
        @ViewBuilder content: () -> Content
    ) {
        self.header = header
        self.footer = footer
        self.separatorInset = separatorInset
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let header {
                GroupedHeader(header)
                    .padding(.horizontal, Spacing.lg)
            }
            Group(subviews: content) { rows in
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        row
                        if row.id != rows.last?.id {
                            RowSeparator(inset: separatorInset)
                        }
                    }
                }
            }
            .environment(\.isInsideSurface, true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: .rect(cornerRadius: Radius.card))
            .clipShape(.rect(cornerRadius: Radius.card))
            if let footer {
                Text(footer)
                    .font(Typography.note)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
            }
        }
    }
}

/// GroupedHeader 是分组上方的小标题：脚注字号、次要色。`GroupedSection` 的标题与可折叠分组（`DisclosureSection`）的标题都用它，
/// 左右的缩进由调用方按分组里文字的起点补（`Spacing.lg`）。
public struct GroupedHeader: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(Typography.note)
            .foregroundStyle(.inkSoft)
            .accessibilityAddTraits(.isHeader)
    }
}

/// RowSeparator 是行与行之间的发丝线：粗细是一个物理像素，颜色用 `line`。
private struct RowSeparator: View {
    let inset: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Token.line)
            .frame(height: 1 / displayScale)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}

/// GroupedRowButtonStyle 让整行都能点，按下时整行变灰（和系统列表的高亮一样、不做缩放）。
/// 用在 `Button` 与 `NavigationLink` 上：`NavigationLink(value:) { GroupedRow(…, showsChevron: true) }.buttonStyle(.groupedRow)`。
public struct GroupedRowButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PressableRow(isPressed: configuration.isPressed) { configuration.label }
    }
}

/// PressableRow 画按下时的高亮；环境里的明暗只有视图里才读得到，所以不能直接写在 `makeBody` 里。
private struct PressableRow<Label: View>: View {
    let isPressed: Bool
    @ViewBuilder let label: Label
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        label
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isPressed ? Token.shade.opacity(ShadeLevel.soft.opacity(in: colorScheme)) : Color.clear)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == GroupedRowButtonStyle {
    public static var groupedRow: GroupedRowButtonStyle { GroupedRowButtonStyle() }
}

/// GroupedRow 是分组里普通的一行：左边可选的图标，中间是标题与副标题，右边是值、自定义附件与可选的箭头。
/// 辅助功能字号下图标挪到文字上面、值换到标题下面，不挤、不截断（不用 `ViewThatFits`：它选中备选之后，长文字会被截成「…」）。
/// 没有附件时整行合成一个无障碍元素，读作「标题，值」。
/// 标题或值是邮箱、编号这类不能从中间断开的一串时，`titleFitsOnOneLine`、`valueFitsOnOneLine` 置真：放不下宁可缩小，也不在字母中间折行。
public struct GroupedRow<Accessory: View>: View {
    private let title: String
    private let subtitle: String?
    private let value: String?
    private let systemImage: String?
    private let iconTint: Color
    private let showsChevron: Bool
    private let valueFitsOnOneLine: Bool
    private let titleFitsOnOneLine: Bool
    private let accessory: Accessory
    @ScaledMetric(relativeTo: .title3) private var iconWidth: CGFloat = 28
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(
        _ title: String, subtitle: String? = nil, value: String? = nil, systemImage: String? = nil,
        iconTint: Color = Token.accent, showsChevron: Bool = false, valueFitsOnOneLine: Bool = false,
        titleFitsOnOneLine: Bool = false, @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.systemImage = systemImage
        self.iconTint = iconTint
        self.showsChevron = showsChevron
        self.valueFitsOnOneLine = valueFitsOnOneLine
        self.titleFitsOnOneLine = titleFitsOnOneLine
        self.accessory = accessory()
    }

    public var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                HStack(spacing: Spacing.md) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        icon
                        texts
                        valueText
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    trailing(includesValue: false)
                }
            } else {
                HStack(spacing: Spacing.md) {
                    icon
                    texts
                    Spacer(minLength: Spacing.sm)
                    trailing(includesValue: true)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(minHeight: Metrics.minTapTarget)
        .accessibilityElement(children: Accessory.self == EmptyView.self ? .combine : .contain)
    }

    @ViewBuilder private var icon: some View {
        if let systemImage {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(iconTint)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.rowTitle)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(titleFitsOnOneLine ? 1 : nil)
                .minimumScaleFactor(titleFitsOnOneLine ? 0.5 : 1)
            if let subtitle {
                Text(subtitle)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    @ViewBuilder private var valueText: some View {
        if let value {
            Text(value)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.leading)
                .lineLimit(valueFitsOnOneLine ? 1 : nil)
                .minimumScaleFactor(valueFitsOnOneLine ? 0.5 : 1)
        }
    }

    private func trailing(includesValue: Bool) -> some View {
        HStack(spacing: Spacing.sm) {
            if includesValue { valueText }
            accessory
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension GroupedRow where Accessory == EmptyView {
    public init(
        _ title: String, subtitle: String? = nil, value: String? = nil, systemImage: String? = nil,
        iconTint: Color = Token.accent, showsChevron: Bool = false, valueFitsOnOneLine: Bool = false,
        titleFitsOnOneLine: Bool = false
    ) {
        self.init(
            title, subtitle: subtitle, value: value, systemImage: systemImage, iconTint: iconTint,
            showsChevron: showsChevron, valueFitsOnOneLine: valueFitsOnOneLine,
            titleFitsOnOneLine: titleFitsOnOneLine
        ) { EmptyView() }
    }
}

/// GroupedToggleRow 是带开关的一行：标题与副标题在左，开关在右，整行读作一个开关。
public struct GroupedToggleRow: View {
    private let title: String
    private let subtitle: String?
    @Binding private var isOn: Bool

    public init(_ title: String, subtitle: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
    }

    public var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.minTapTarget)
    }
}

/// GroupedButtonRow 是整行都能点的操作：强调色文字，危险的操作用红色，和系统设置里的「退出登录」同一种做法。
/// `isLoading` 时行尾转圈、整行暂时点不了；被 `.disabled(_:)` 禁用时整行变淡（自定义的按钮样式系统不会替我们变淡）。
public struct GroupedButtonRow: View {
    public enum Tone: Sendable {
        case accent
        case danger
    }

    private let title: String
    private let systemImage: String?
    private let tone: Tone
    private let isLoading: Bool
    private let action: @MainActor () -> Void
    @ScaledMetric(relativeTo: .title3) private var iconWidth: CGFloat = 28
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ title: String, systemImage: String? = nil, tone: Tone = .accent, isLoading: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.md) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title3)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(Typography.rowTitle)
                    .multilineTextAlignment(.leading)
                if isLoading {
                    Spacer(minLength: Spacing.sm)
                    ProgressView()
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(tone == .danger ? Token.danger : Token.link)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        }
        .buttonStyle(.groupedRow)
        .opacity(isEnabled && !isLoading ? 1 : 0.5)
        .disabled(isLoading)
        .accessibilityValue(isLoading ? "正在处理" : "")
    }
}
