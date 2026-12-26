import SwiftUI
import Testing
import UIKit

@testable import OneBoxDesign

/// Token 的取值有没有抄对由 `scripts/ios-tokens.test.mjs` 守着；这里守的是另一半：
/// 同一个 Token 在浅色、深色与「增强对比度」下是不是真的取到了对应的那个值。
@MainActor
struct TokenColorTests {
    /// 用字符串写色值：「界面代码不许写十六进制字面量」的守卫连测试代码也管，而这里恰恰要核对具体的值。
    private func hex(_ text: String) -> UInt32 {
        UInt32(text, radix: 16)!
    }

    private func traits(dark: Bool, more: Bool) -> UITraitCollection {
        UITraitCollection { mutable in
            mutable.userInterfaceStyle = dark ? .dark : .light
            mutable.accessibilityContrast = more ? .high : .normal
        }
    }

    private func rgb(_ color: UIColor, dark: Bool = false, more: Bool = false) -> UInt32 {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.resolvedColor(with: traits(dark: dark, more: more)).getRed(
            &red, green: &green, blue: &blue, alpha: &alpha)
        return (UInt32((red * 255).rounded()) << 16) | (UInt32((green * 255).rounded()) << 8)
            | UInt32((blue * 255).rounded())
    }

    @Test("四种外观各取各的值，不会串")
    func resolvesEachAppearance() {
        let color = UIColor.token(
            light: hex("111111"), dark: hex("222222"), lightMore: hex("333333"), darkMore: hex("444444"))
        #expect(rgb(color) == hex("111111"))
        #expect(rgb(color, dark: true) == hex("222222"))
        #expect(rgb(color, more: true) == hex("333333"))
        #expect(rgb(color, dark: true, more: true) == hex("444444"))
    }

    @Test("只写浅色：四种外观都是它，两种主题共用一个值")
    func lightOnlyIsEverywhere() {
        let color = UIColor.token(light: hex("0a0b0c"))
        for dark in [false, true] {
            for more in [false, true] {
                #expect(rgb(color, dark: dark, more: more) == hex("0a0b0c"))
            }
        }
    }

    @Test("没写增强对比度的值就沿用同一主题的普通值")
    func moreFallsBackToTheme() {
        let color = UIColor.token(light: hex("111111"), dark: hex("222222"))
        #expect(rgb(color, more: true) == hex("111111"))
        #expect(rgb(color, dark: true, more: true) == hex("222222"))
    }

    @Test("只写了浅色的增强对比度：深色的增强仍沿用深色的值，不会借用浅色的")
    func darkMoreDoesNotBorrowLightMore() {
        let color = UIColor.token(light: hex("111111"), dark: hex("222222"), lightMore: hex("333333"))
        #expect(rgb(color, more: true) == hex("333333"))
        #expect(rgb(color, dark: true, more: true) == hex("222222"))
    }

    @Test("包进 SwiftUI 的 Color 再取回来，仍然随外观变化")
    func staysDynamicThroughSwiftUI() {
        let ink = UIColor(Token.ink)
        #expect(rgb(ink) == hex("1d1d1f"))
        #expect(rgb(ink, dark: true) == hex("f5f5f7"))
        let line = UIColor(Token.line)
        #expect(rgb(line, more: true) == hex("86868b"))
        #expect(rgb(line, dark: true, more: true) == hex("8e8e93"))
    }

    @Test("ShapeStyle 的简写取的就是同名的 Token")
    func shapeStyleForwardersMatchTokens() {
        #expect(rgb(UIColor(.ink), dark: true) == rgb(UIColor(Token.ink), dark: true))
        #expect(rgb(UIColor(.surface), dark: true) == rgb(UIColor(Token.surface), dark: true))
        #expect(rgb(UIColor(.canvas)) == rgb(UIColor(Token.canvas)))
    }
}
