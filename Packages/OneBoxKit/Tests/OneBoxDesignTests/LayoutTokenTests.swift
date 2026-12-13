import SwiftUI
import Testing

@testable import OneBoxDesign

/// 间距、圆角与触觉的取值：数值有没有抄对 Web 由 `scripts/ios-tokens.test.mjs` 守着，这里守的是 iOS 自己的规则。
struct LayoutTokenTests {
    @Test("间距档位都在 4 点的网格上，并且逐档变大")
    func spacingStepsAreOnTheFourPointGrid() {
        let steps = [Spacing.xs, Spacing.sm, Spacing.md, Spacing.lg, Spacing.xl, Spacing.xxl]
        for step in steps {
            #expect(step.truncatingRemainder(dividingBy: 4) == 0, "\(step) 不是 4 的倍数")
        }
        #expect(steps == steps.sorted())
        #expect(Set(steps).count == steps.count)
    }

    @Test("卡片 26、控件 16、缩略图 8：卡片与控件的圆角与 Web 不同，登记在 ios-tokens 的偏离名单里")
    func radiiFollowTheNativeScale() {
        #expect(Radius.card == 26)
        #expect(Radius.control == 16)
        #expect(Radius.thumb == 8)
        #expect(Radius.thumb < Radius.control)
        #expect(Radius.control < Radius.card)
    }

    @Test("可点区域不小于 44 点")
    func minimumTapTarget() {
        #expect(Metrics.minTapTarget == 44)
    }

    @Test("触觉到系统反馈的对应：成功、警告、失败、选择与两档轻重")
    func hapticsMapToTheSystemFeedback() {
        #expect(Haptic.success.feedback == .success)
        #expect(Haptic.warning.feedback == .warning)
        #expect(Haptic.error.feedback == .error)
        #expect(Haptic.selection.feedback == .selection)
        #expect(Haptic.light.feedback == .impact(weight: .light))
        #expect(Haptic.medium.feedback == .impact(weight: .medium))
    }
}
