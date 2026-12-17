import CoreGraphics
import Testing

@testable import ToolPlaces

struct ViewerGeometryTests {
    @Test("松手速度按剩余距离归一化成弹簧初速度，手指还往下时初速度朝目标的反方向")
    func releaseVelocityKeepsDirection() {
        let draggingDown = ViewerGeometry.releaseVelocity(fingerVelocity: 1040, from: 560, to: 300)
        #expect(abs(draggingDown + 4) < 0.0001, "往下的手指速度与目标方向相反：\(draggingDown)")
        let movingToTarget = ViewerGeometry.releaseVelocity(fingerVelocity: 520, from: 300, to: 560)
        #expect(abs(movingToTarget - 2) < 0.0001)
    }

    @Test("手指没在动，或者目标就在当前处时不给初速度")
    func releaseVelocityStill() {
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 0, from: 560, to: 300) == 0)
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 1000, from: 300, to: 300.4) == 0)
    }

    @Test("特别快的甩动把归一化初速度封顶，免得飞出屏幕")
    func releaseVelocityClamps() {
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 10000, from: 560, to: 300) == -6)
        #expect(ViewerGeometry.releaseVelocity(fingerVelocity: 10000, from: 300, to: 560) == 6)
    }

    @Test("往下拖的背景变淡按 320 点封顶，往上拖不改变背景")
    func dismissFraction() {
        #expect(ViewerGeometry.dismissFraction(for: 160) == 0.5)
        #expect(ViewerGeometry.dismissFraction(for: 500) == 1)
        #expect(ViewerGeometry.dismissFraction(for: -40) == 0)
    }
}
