import SwiftUI
import Testing

@testable import OneBoxDesign

struct ShadeLevelTests {
    @Test("深色底上每一档都比浅色的更浓：同样的透明度在黑底上看不出来")
    func darkIsDenserThanLight() {
        for level in [ShadeLevel.faint, .soft] {
            #expect(level.opacity(in: .dark) > level.opacity(in: .light))
        }
    }

    @Test("浅色的数值与 Web 的 shade/5、shade/8 一致，并且 soft 比 faint 浓")
    func lightMatchesTheWebScale() {
        #expect(ShadeLevel.faint.opacity(in: .light) == 0.05)
        #expect(ShadeLevel.soft.opacity(in: .light) == 0.08)
        #expect(ShadeLevel.soft.opacity(in: .dark) > ShadeLevel.faint.opacity(in: .dark))
    }
}
