import CoreGraphics
import Testing

@testable import ToolWeizhang

/// 放大查看一张图的数学：倍数的范围、平移的边界、双击。手势本身在视图里，由界面测试守着。
struct ZoomStateTests {
    private let frame = CGSize(width: 300, height: 200)

    @Test("一开始是原样：一倍、居中、没有放大")
    func startsPlain() {
        let zoom = ZoomState()
        #expect(zoom.scale == 1)
        #expect(zoom.offset == .zero)
        #expect(!zoom.isZoomed)
    }

    @Test("倍数夹在一倍到上限之间：缩不到比原样更小，也放不过上限")
    func scaleIsClamped() {
        var zoom = ZoomState()
        zoom.setScale(0.3, in: frame)
        #expect(zoom.scale == 1)
        zoom.setScale(2, in: frame)
        #expect(zoom.scale == 2)
        #expect(zoom.isZoomed)
        zoom.setScale(50, in: frame)
        #expect(zoom.scale == ZoomState.maxScale)
    }

    @Test("没放大时拖不动：平移总是零")
    func cannotPanWhenNotZoomed() {
        var zoom = ZoomState()
        zoom.setOffset(CGSize(width: 80, height: -40), in: frame)
        #expect(zoom.offset == .zero)
    }

    @Test("放大之后平移不能把图拖出框外：两边各多出的一半就是边界")
    func panIsKeptInsideTheImage() {
        var zoom = ZoomState()
        zoom.setScale(2, in: frame)
        zoom.setOffset(CGSize(width: 1000, height: -1000), in: frame)
        #expect(zoom.offset == CGSize(width: 150, height: -100))
        zoom.setOffset(CGSize(width: 40, height: 10), in: frame)
        #expect(zoom.offset == CGSize(width: 40, height: 10))
    }

    @Test("缩小时偏移跟着收：原来的偏移在新的倍数下可能已经出了边界")
    func shrinkingPullsTheOffsetBack() {
        var zoom = ZoomState()
        zoom.setScale(3, in: frame)
        zoom.setOffset(CGSize(width: 300, height: 200), in: frame)
        #expect(zoom.offset == CGSize(width: 300, height: 200))
        zoom.setScale(1.5, in: frame)
        #expect(zoom.offset == CGSize(width: 75, height: 50))
        zoom.setScale(1, in: frame)
        #expect(zoom.offset == .zero)
    }

    @Test("双击：没放大就放大到固定倍数，放大了就复原并居中")
    func doubleTapToggles() {
        var zoom = ZoomState()
        zoom.toggle(in: frame)
        #expect(zoom.scale == ZoomState.doubleTapScale)
        zoom.setOffset(CGSize(width: 50, height: 20), in: frame)
        zoom.toggle(in: frame)
        #expect(zoom.scale == 1)
        #expect(zoom.offset == .zero)
    }

    @Test("放大到一半（捏合到 1.4 倍）再双击：也是复原，而不是再放大")
    func doubleTapFromAPartialZoomResets() {
        var zoom = ZoomState()
        zoom.setScale(1.4, in: frame)
        zoom.toggle(in: frame)
        #expect(zoom.scale == 1)
    }
}
