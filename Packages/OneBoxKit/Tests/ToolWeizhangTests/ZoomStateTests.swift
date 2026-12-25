import Testing

@testable import ToolWeizhang

/// 放大截图的规则：倍数范围、双击目标与读屏调节；手势与滚动由 `ZoomableShotView` 里的 `UIScrollView` 做。
struct ZoomStateTests {
    @Test("倍数固定在 1 到 5 倍，双击放大到 2.5 倍")
    func constants() {
        #expect(ZoomState.maxScale == 5)
        #expect(ZoomState.doubleTapScale == 2.5)
    }

    @Test("算不算放大着：浮点误差以内不算，超过 1.001 才算")
    func isZoomed() {
        #expect(!ZoomState.isZoomed(1))
        #expect(!ZoomState.isZoomed(1.001))
        #expect(ZoomState.isZoomed(1.002))
        #expect(ZoomState.isZoomed(2.5))
    }

    @Test("双击：没放大到 2.5 倍，放大了（哪怕只放大一点）就复原")
    func doubleTapTarget() {
        #expect(ZoomState.doubleTapTarget(from: 1) == ZoomState.doubleTapScale)
        #expect(ZoomState.doubleTapTarget(from: 1.4) == 1)
        #expect(ZoomState.doubleTapTarget(from: 2.5) == 1)
        #expect(ZoomState.doubleTapTarget(from: ZoomState.maxScale) == 1)
    }

    @Test("读屏上下调节每次改一倍，夹在 1 到上限之间")
    func stepped() {
        #expect(ZoomState.stepped(1, by: 1) == 2)
        #expect(ZoomState.stepped(2, by: 1) == 3)
        #expect(ZoomState.stepped(1, by: -1) == 1)
        #expect(ZoomState.stepped(4.5, by: 1) == ZoomState.maxScale)
        #expect(ZoomState.stepped(5, by: 1) == ZoomState.maxScale)
        #expect(ZoomState.stepped(3, by: -1) == 2)
    }
}
