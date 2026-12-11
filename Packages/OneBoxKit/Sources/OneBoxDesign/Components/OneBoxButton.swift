import SwiftUI

/// ButtonVariant 是按钮的几种长相，对应 Web `AppleButton` 的 variant。
/// 一个页面至多一个 `primary` 级的实心按钮（主要、危险确认、涨、跌都是），对应 Web「一个页面只有一个主按钮」。
public enum ButtonVariant: Sendable, CaseIterable {
    /// primary 是页面上最主要的动作：强调色的实心按钮。
    case primary
    /// secondary 是次要动作：同一个色的淡底加本色字。
    case secondary
    /// plain 是朴素的文字按钮，链接蓝，没有底。
    case plain
    /// danger 是有风险的动作的入口（重启、清空）：红色的淡底加红字，还不是最后一步，所以不抢眼。
    case danger
    /// dangerSolid 是危险动作的确认那一步：红色实心，白字；`TwoStepButton` 在确认态自己换上它。
    case dangerSolid
    /// rise 与 fall 是涨红跌绿的方向按钮（做多、做空），不表示成功或危险。
    case rise
    case fall
}

/// ButtonSize 是按钮的尺寸：`small` 给一行里放不下大按钮的地方，点击范围仍不小于 44 pt。
public enum ButtonSize: Sendable {
    case regular
    case small
}

/// OneBoxButton 是全 App 统一的按钮：圆角矩形（`Radius.control`）、可带图标、带加载态（转圈加禁用，对应 Web 的 `loading`）。
/// 内容里的按钮是实色的，不用玻璃（玻璃只给导航栏、标签栏与悬浮层）。禁用用 SwiftUI 的 `.disabled(_:)`，和系统按钮一样。
public struct OneBoxButton: View {
    private let title: String
    private let systemImage: String?
    private let variant: ButtonVariant
    private let size: ButtonSize
    private let isLoading: Bool
    private let fullWidth: Bool
    private let action: @MainActor () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ title: String, systemImage: String? = nil, variant: ButtonVariant = .primary, size: ButtonSize = .regular,
        isLoading: Bool = false, fullWidth: Bool = false, action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.variant = variant
        self.size = size
        self.isLoading = isLoading
        self.fullWidth = fullWidth
        self.action = action
    }

    public var body: some View {
        styled
            .buttonBorderShape(.roundedRectangle(radius: Radius.control))
            .controlSize(size == .regular ? .large : .regular)
            .frame(minWidth: Metrics.minTapTarget)
            .opacity(dimsItself && (isLoading || !isEnabled) ? 0.5 : 1)
            .disabled(isLoading)
            .accessibilityValue(isLoading ? "正在处理" : "")
    }

    /// dimsItself 说明禁用时要不要自己变淡：有底的几种禁用时系统会把它变灰，朴素的文字按钮的颜色是我们指定的，
    /// 系统不会替我们变淡，所以照 Web 的 `disabled:opacity-50` 自己做。
    private var dimsItself: Bool { variant == .plain }

    private var button: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                if isLoading {
                    // 不用 ProgressView：它按强调色着色，实心按钮上会是蓝配蓝；这个符号跟随按钮文字的颜色，和 Web 的 currentColor 一样。
                    Image(systemName: "progress.indicator")
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            // 最小高度放在标签里而不是外面：这样按钮的底与可点范围一起撑高，不会出现看着小、点着也只有那么小的情况。
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: size == .small ? Self.smallLabelHeight : nil)
        }
    }

    /// smallLabelHeight 是小号按钮标签的最小高度：加上系统常规控件在标签上下垫的边，整个按钮正好不小于 44 pt
    /// （界面测试 `testButtonsMeetTheMinimumTapTarget` 量着它）。大号控件本来就高过 44，不用补。
    private static let smallLabelHeight: CGFloat = 30

    @ViewBuilder private var styled: some View {
        switch variant {
        case .primary:
            button.buttonStyle(.borderedProminent).tint(Token.accent)
        case .secondary:
            button.buttonStyle(.bordered).tint(Token.link)
        case .plain:
            button.buttonStyle(.plain).foregroundStyle(Token.link)
        case .danger:
            button.buttonStyle(.bordered).tint(Token.danger)
        case .dangerSolid:
            button.buttonStyle(.borderedProminent).tint(Token.dangerSolid)
        case .rise:
            button.buttonStyle(.borderedProminent).tint(Token.riseSolid)
        case .fall:
            button.buttonStyle(.borderedProminent).tint(Token.fallSolid)
        }
    }
}
