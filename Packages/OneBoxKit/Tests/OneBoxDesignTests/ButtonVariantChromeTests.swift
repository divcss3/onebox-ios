import SwiftUI
import Testing

@testable import OneBoxDesign

@Test("ButtonVariant 映射到玻璃按钮样式")
func buttonVariantChromeMapping() {
    #expect(ButtonVariant.primary.chrome == .glassProminent)
    #expect(ButtonVariant.dangerSolid.chrome == .glassProminent)
    #expect(ButtonVariant.rise.chrome == .glassProminent)
    #expect(ButtonVariant.fall.chrome == .glassProminent)

    #expect(ButtonVariant.secondary.chrome == .glass)
    #expect(ButtonVariant.danger.chrome == .glass)

    #expect(ButtonVariant.plain.chrome == .plain)
}

@Test("玻璃按钮的 tint 与 variant 一一对应")
func buttonVariantGlassTint() {
    #expect(ButtonVariant.primary.glassTint == Token.accent)
    #expect(ButtonVariant.secondary.glassTint == Token.link)
    #expect(ButtonVariant.danger.glassTint == Token.danger)
    #expect(ButtonVariant.dangerSolid.glassTint == Token.dangerSolid)
    #expect(ButtonVariant.rise.glassTint == Token.riseSolid)
    #expect(ButtonVariant.fall.glassTint == Token.fallSolid)
    #expect(ButtonVariant.plain.glassTint == nil)
}
