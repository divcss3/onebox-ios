import SwiftUI

/// Radius 是圆角。`card` 抄自 `main.css` 的 `--radius-card`；`control` 与 `thumb` 是 iOS 自己的取值
/// （控件 Web 是 10、iOS 取 16，登记在 `scripts/ios-tokens.test.mjs` 的偏离名单里）：Telegram 与系统的分组列表、
/// 按钮、输入框都是大圆角；`thumb` 给缩略图与图标块，比控件小一档才不会糊成圆。圆角一律用连续曲线（`.continuous`），与系统控件一致。
public enum Radius {
    public static let card: CGFloat = 16
    public static let control: CGFloat = 16
    public static let thumb: CGFloat = 8
}

/// Elevation 是一档阴影，数值照 CSS 的 `box-shadow: x y blur rgb(0 0 0 / 不透明度)` 写，浅色与深色各一个不透明度：
/// 黑底上浅色阴影看不见，深色的要更浓才托得出卡片。
public struct Elevation: Sendable, Equatable {
    public let x: CGFloat
    public let y: CGFloat
    public let blur: CGFloat
    public let light: Double
    public let dark: Double

    public init(x: CGFloat, y: CGFloat, blur: CGFloat, light: Double, dark: Double) {
        self.x = x
        self.y = y
        self.blur = blur
        self.light = light
        self.dark = dark
    }

    /// radius 是 SwiftUI 的阴影半径：它是高斯模糊的标准差，CSS 的 blur 是模糊的整个宽度，所以是它的两倍。
    public var radius: CGFloat { blur / 2 }

    /// opacity 是当前主题下阴影的不透明度。
    public func opacity(isDark: Bool) -> Double { isDark ? dark : light }
}

/// Shadow 是阴影的档位，抄自 `main.css` 的 `--shadow-*`。分组与卡片是平的、不用阴影；
/// 阴影只留给真正浮在内容之上的东西（输入条、地图上的标记）。
public enum Shadow {
    public static let card = Elevation(x: 0, y: 2, blur: 12, light: 0.04, dark: 0.5)
    public static let cardHover = Elevation(x: 0, y: 6, blur: 20, light: 0.07, dark: 0.7)
}

/// Motion 是动画的曲线。`standard` 与 `--ease-standard` 同一条、时长默认是 Web 按钮的 150 毫秒（`duration-150`），
/// 只给颜色与渐隐这类没有位移的变化；位移、展开与出现用弹簧（`spring`、`snappy`），手感与系统的动画一致，不做生硬的瞬切。
/// 用的地方要自己照 `accessibilityReduceMotion` 去掉位移，只留渐隐与颜色变化（`View.animated(_:value:)` 已经照做）。
public enum Motion {
    public static func standard(duration: Double = 0.15) -> Animation {
        .timingCurve(0.25, 0.1, 0.25, 1, duration: duration)
    }

    /// spring 是出现、移动用的弹簧：带一点回弹但不夸张。
    public static var spring: Animation { .spring(duration: 0.4, bounce: 0.2) }

    /// snappy 是展开、折叠、切换用的弹簧：利落、几乎没有回弹。
    public static var snappy: Animation { .snappy(duration: 0.3) }
}

/// Metrics 是 Apple 的触控规范，不是 Web 的 Token。
public enum Metrics {
    /// minTapTarget 是可点区域的最小边长（点）：再小的控件也要把点击范围撑到这么大。
    public static let minTapTarget: CGFloat = 44
}

extension View {
    /// elevation 给视图加一档阴影。阴影色取 `scrim`（两种主题都是纯黑，`shade` 在深色下是白的，不能用），不透明度随主题。
    public func elevation(_ elevation: Elevation) -> some View {
        modifier(ElevationModifier(elevation: elevation))
    }
}

extension View {
    /// animated 在 `value` 变化时播放动画；系统开了「减弱动态效果」就不播，直接切换。
    public func animated<Value: Equatable>(_ animation: Animation = Motion.snappy, value: Value) -> some View {
        modifier(AnimatedModifier(animation: animation, value: value))
    }
}

private struct AnimatedModifier<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

private struct ElevationModifier: ViewModifier {
    let elevation: Elevation
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.shadow(
            color: Token.scrim.opacity(elevation.opacity(isDark: colorScheme == .dark)),
            radius: elevation.radius, x: elevation.x, y: elevation.y)
    }
}
