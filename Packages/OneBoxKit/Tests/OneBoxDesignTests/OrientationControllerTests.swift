import Testing
import UIKit

@testable import OneBoxDesign

/// MaskRecorder 记下控制器每次请求窗口场景更新的方向，替代真实的 UIWindowScene。
@MainActor
private final class MaskRecorder {
    var masks: [UIInterfaceOrientationMask] = []
}

@MainActor
@Suite("OrientationController：默认锁竖屏，只有明确放开时才允许横屏")
struct OrientationControllerTests {
    @Test("默认是竖屏，且创建时不打扰窗口场景")
    func defaultsToPortrait() {
        let recorder = MaskRecorder()
        let controller = OrientationController { recorder.masks.append($0) }

        #expect(controller.supportedOrientations == .portrait)
        #expect(!controller.allowsLandscape)
        #expect(recorder.masks.isEmpty)
    }

    @Test("放开时允许竖屏与左右横屏，重复放开不重复请求")
    func enablingRequestsPortraitAndBothLandscapesOnce() {
        let recorder = MaskRecorder()
        let controller = OrientationController { recorder.masks.append($0) }

        controller.setAllowsLandscape(true)

        let mask: UIInterfaceOrientationMask = [.portrait, .landscapeLeft, .landscapeRight]
        #expect(controller.allowsLandscape)
        #expect(controller.supportedOrientations == mask)
        #expect(recorder.masks == [mask])
        controller.setAllowsLandscape(true)
        #expect(recorder.masks == [mask])
    }

    @Test("收回时强制竖屏，重复收回不重复请求")
    func disablingForcesPortraitOnce() {
        let recorder = MaskRecorder()
        let controller = OrientationController { recorder.masks.append($0) }

        controller.setAllowsLandscape(true)
        controller.setAllowsLandscape(false)

        #expect(!controller.allowsLandscape)
        #expect(controller.supportedOrientations == .portrait)
        #expect(recorder.masks == [[.portrait, .landscapeLeft, .landscapeRight], .portrait])
        controller.setAllowsLandscape(false)
        #expect(recorder.masks.count == 2)
    }

    @Test("reset 只在放开过时请求转回竖屏")
    func resetReturnsToPortraitOnlyWhenNeeded() {
        let recorder = MaskRecorder()
        let controller = OrientationController { recorder.masks.append($0) }

        controller.reset()
        #expect(recorder.masks.isEmpty)

        controller.setAllowsLandscape(true)
        controller.reset()
        #expect(!controller.allowsLandscape)
        #expect(recorder.masks == [[.portrait, .landscapeLeft, .landscapeRight], .portrait])
    }
}
