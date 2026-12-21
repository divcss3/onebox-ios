import SwiftUI
import UIKit

/// Token 是设计系统的颜色表：名字与 Web `main.css` 里的 `--color-*` 一一对应（`ink-soft` ↔ `inkSoft`），
/// 取值逐个抄自那里，`scripts/ios-tokens.test.mjs` 逐个比对（浅色、深色与两种「增强对比度」）。
/// 界面里的每一种颜色都从这里取，不写原始色值、不用系统命名色。
///
/// 一个 Token 一行，那个测试逐行解析，所以不要折行或换写法。参数：`light` 是浅色；`dark` 是深色，不写就和浅色一样
/// （实心底色上放的是白字，两种主题取同一个值）；`lightMore`、`darkMore` 是系统打开「增强对比度」后的值，
/// 不写就沿用同一主题的普通值。
///
/// 用法是 `.foregroundStyle(.ink)`、`.background(.surface)`（下面的 `ShapeStyle` 简写）。
/// `link` 与 SwiftUI 自带的 `.link` 同名、`accent` 与 Xcode 给资源目录生成的符号同名，这两个只走 `Token.link`、`Token.accent`。
public enum Token {
    // 底色与线条
    public static let canvas = Color.token(light: 0xf5f5f7, dark: 0x000000)
    public static let surface = Color.token(light: 0xffffff, dark: 0x1c1c1e)
    public static let line = Color.token(light: 0xd2d2d7, dark: 0x38383a, lightMore: 0x86868b, darkMore: 0x8e8e93)
    // 文字
    public static let ink = Color.token(light: 0x1d1d1f, dark: 0xf5f5f7)
    public static let inkSoft = Color.token(light: 0x6e6e73, dark: 0xa1a1a6, lightMore: 0x1d1d1f, darkMore: 0xf5f5f7)
    public static let inkMuted = Color.token(light: 0x86868b, dark: 0x8e8e93, lightMore: 0x515154, darkMore: 0xd1d1d6)
    // 强调与语义
    public static let accent = Color.token(light: 0x0071e3)
    public static let accentHover = Color.token(light: 0x0077ed)
    public static let accentPress = Color.token(light: 0x006edb)
    public static let link = Color.token(light: 0x0066cc, dark: 0x2997ff)
    public static let danger = Color.token(light: 0xd70015, dark: 0xff453a)
    public static let success = Color.token(light: 0x1f7a35, dark: 0x30d158)
    public static let warning = Color.token(light: 0xb25000, dark: 0xff9f0a)
    // 涨红跌绿（只用于盈亏）
    public static let rise = Color.token(light: 0xcf1322, dark: 0xff5a52)
    public static let fall = Color.token(light: 0x137333, dark: 0x30d158)
    // 反色读数气泡（ink 底）上的涨跌字：浅色下气泡是深色，用亮一档的两种色；深色下气泡变浅，用深一档。
    public static let riseOnInk = Color.token(light: 0xff5a52, dark: 0xcf1322)
    public static let fallOnInk = Color.token(light: 0x30d158, dark: 0x137333)
    // 要放白字的实心底色，两种主题同值
    public static let dangerSolid = Color.token(light: 0xd70015)
    public static let riseSolid = Color.token(light: 0xcf1322)
    public static let riseSolidHover = Color.token(light: 0xba111f)
    public static let riseSolidPress = Color.token(light: 0xa60f1b)
    public static let fallSolid = Color.token(light: 0x137333)
    public static let fallSolidHover = Color.token(light: 0x11682e)
    public static let fallSolidPress = Color.token(light: 0x0f5c29)
    // 放在实心底色上的字：白，两种主题同值
    public static let onSolid = Color.token(light: 0xffffff)
    // 半透明着色层与遮罩：shade 浅色是黑、深色是白，要加透明度用（`Token.shade.opacity(0.08)`）
    public static let shade = Color.token(light: 0x000000, dark: 0xffffff)
    public static let scrim = Color.token(light: 0x000000)
    public static let thumb = Color.token(light: 0xffffff, dark: 0x636366)
    // 基金类型徽标与 K 线均线：只用来区分，不表示涨跌
    public static let fundNasdaq = Color.token(light: 0x1a73e8)
    public static let fundSp500 = Color.token(light: 0xc0392b)
    public static let fundRussell = Color.token(light: 0x5b21b6)
    public static let emaFast = Color.token(light: 0xf59e0b)
    public static let emaMid = Color.token(light: 0x007aff)
    public static let emaSlow = Color.token(light: 0xc026d3)
}

extension ShapeStyle where Self == Color {
    public static var canvas: Color { Token.canvas }
    public static var surface: Color { Token.surface }
    public static var line: Color { Token.line }
    public static var ink: Color { Token.ink }
    public static var inkSoft: Color { Token.inkSoft }
    public static var inkMuted: Color { Token.inkMuted }
    public static var accentHover: Color { Token.accentHover }
    public static var accentPress: Color { Token.accentPress }
    public static var danger: Color { Token.danger }
    public static var success: Color { Token.success }
    public static var warning: Color { Token.warning }
    public static var rise: Color { Token.rise }
    public static var fall: Color { Token.fall }
    public static var riseOnInk: Color { Token.riseOnInk }
    public static var fallOnInk: Color { Token.fallOnInk }
    public static var dangerSolid: Color { Token.dangerSolid }
    public static var riseSolid: Color { Token.riseSolid }
    public static var riseSolidHover: Color { Token.riseSolidHover }
    public static var riseSolidPress: Color { Token.riseSolidPress }
    public static var fallSolid: Color { Token.fallSolid }
    public static var fallSolidHover: Color { Token.fallSolidHover }
    public static var fallSolidPress: Color { Token.fallSolidPress }
    public static var onSolid: Color { Token.onSolid }
    public static var shade: Color { Token.shade }
    public static var scrim: Color { Token.scrim }
    public static var thumb: Color { Token.thumb }
    public static var fundNasdaq: Color { Token.fundNasdaq }
    public static var fundSp500: Color { Token.fundSp500 }
    public static var fundRussell: Color { Token.fundRussell }
    public static var emaFast: Color { Token.emaFast }
    public static var emaMid: Color { Token.emaMid }
    public static var emaSlow: Color { Token.emaSlow }
}

extension Color {
    /// token 造一个随外观变化的颜色，只给 `Token` 用，所以不公开：别处造颜色就是绕过了 Token。
    static func token(light: UInt32, dark: UInt32? = nil, lightMore: UInt32? = nil, darkMore: UInt32? = nil) -> Color {
        Color(uiColor: .token(light: light, dark: dark, lightMore: lightMore, darkMore: darkMore))
    }
}

extension UIColor {
    /// token 的 UIKit 版：颜色在每次绘制时按当时的 `userInterfaceStyle` 与 `accessibilityContrast` 取值，
    /// 所以系统切换深浅色或打开「增强对比度」时界面立即跟着变，不用重建视图。
    static func token(light: UInt32, dark: UInt32? = nil, lightMore: UInt32? = nil, darkMore: UInt32? = nil) -> UIColor
    {
        let dark = dark ?? light
        let lightMore = lightMore ?? light
        let darkMore = darkMore ?? dark
        return UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let isMore = traits.accessibilityContrast == .high
            let value =
                switch (isDark, isMore) {
                case (false, false): light
                case (true, false): dark
                case (false, true): lightMore
                case (true, true): darkMore
                }
            return UIColor(
                red: CGFloat((value >> 16) & 0xff) / 255,
                green: CGFloat((value >> 8) & 0xff) / 255,
                blue: CGFloat(value & 0xff) / 255,
                alpha: 1)
        }
    }
}
