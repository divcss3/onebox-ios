import SwiftUI
import UIKit

/// CrosshairPan 是只认竖向为主的单指拖动，用来在 K 线上上下移动水平十字线并读价。
/// 图在下单弹层的竖向滚动视图里：竖划一旦认下来就由图自己处理、不滚页面（见 docs/ios.md 的已知差异）；
/// 让外层滚动视图的 pan 等它失败，两边同时想开始时滚动才不会把横线抢走。
struct CrosshairPan: UIGestureRecognizerRepresentable {
    /// onChange 在拖动过程中给出手指在这个视图自己的坐标里的位置。
    let onChange: @MainActor (CGPoint) -> Void
    let onEnd: @MainActor () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// pinnedScroll 记着已经让它等这个手势失败的那个滚动视图，免得每次更新都去重设。
        private weak var pinnedScroll: UIScrollView?

        func pin(_ recognizer: UIGestureRecognizer) {
            guard pinnedScroll == nil else { return }
            var view = recognizer.view?.superview
            while let current = view {
                if let scroll = current as? UIScrollView {
                    scroll.panGestureRecognizer.require(toFail: recognizer)
                    pinnedScroll = scroll
                    return
                }
                view = current.superview
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            pin(gestureRecognizer)
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.y) > abs(velocity.x)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.pin(recognizer)
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            let local: CGPoint? = context.converter.localLocation
            if let local {
                onChange(local)
            }
        case .ended, .cancelled, .failed:
            onEnd()
        default:
            break
        }
    }
}
