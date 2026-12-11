import Testing

@testable import OneBoxDesign

/// 数值有没有抄对由 `scripts/ios-tokens.test.mjs` 守着；这里守的是换算：CSS 的写法到 SwiftUI 的参数。
struct ShapeTokenTests {
    @Test("CSS 的阴影模糊半径是 SwiftUI 阴影半径的两倍")
    func blurIsTwiceTheRadius() {
        #expect(Shadow.card.radius == 6)
        #expect(Shadow.cardHover.radius == 10)
    }

    @Test("阴影的不透明度浅色与深色各一套：深色底上要更浓才看得见")
    func opacityDependsOnAppearance() {
        #expect(Shadow.card.opacity(isDark: false) == 0.04)
        #expect(Shadow.card.opacity(isDark: true) == 0.5)
        #expect(Shadow.cardHover.opacity(isDark: true) > Shadow.cardHover.opacity(isDark: false))
    }

    @Test("悬浮的阴影比卡片的更大更浓")
    func hoverIsLifted() {
        #expect(Shadow.cardHover.y > Shadow.card.y)
        #expect(Shadow.cardHover.blur > Shadow.card.blur)
    }
}

@MainActor
struct LeaveGuardTests {
    @Test("新建时没有未完成的内容，有一句默认的提示")
    func startsClean() {
        let guardian = LeaveGuard()
        #expect(!guardian.isDirty)
        #expect(guardian.message == LeaveGuard.defaultMessage)
    }

    @Test("reset 清掉标记并换回默认提示：切换应用时上一个应用留下的不能带到下一个")
    func resetClearsEverything() {
        let guardian = LeaveGuard()
        guardian.isDirty = true
        guardian.message = "视频还没传完"
        guardian.reset()
        #expect(!guardian.isDirty)
        #expect(guardian.message == LeaveGuard.defaultMessage)
    }
}
