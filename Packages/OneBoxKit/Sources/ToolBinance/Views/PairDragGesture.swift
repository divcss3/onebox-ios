import SwiftUI
import UIKit

/// PairDragGesture 是交易对行上的长按拖动手势：按住 0.5 秒才成立，成立前手指移动超过约 10 点就失败，
/// 把滚动交还给外层 ScrollView；成立后用窗口坐标量拖动距离，长按已认下来后滚动视图不会再抢走触摸。
/// 不能用 SwiftUI 的 `LongPressGesture.sequenced(before: DragGesture)`：它挂在列表行上会截走滚动视图的触摸。
struct PairDragGesture: UIGestureRecognizerRepresentable {
    let onBegin: @MainActor () -> Void
    let onMove: @MainActor (CGFloat) -> Void
    let onEnd: @MainActor () -> Void
    let onCancel: @MainActor () -> Void

    final class Coordinator: NSObject {
        var origin: CGPoint?
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.5
        press.allowableMovement = 10
        return press
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let coordinator = context.coordinator
        switch recognizer.state {
        case .began:
            coordinator.origin = recognizer.location(in: recognizer.view?.window)
            onBegin()
        case .changed:
            guard let origin = coordinator.origin else { return }
            let current = recognizer.location(in: recognizer.view?.window)
            onMove(current.y - origin.y)
        case .ended:
            coordinator.origin = nil
            onEnd()
        case .cancelled, .failed:
            coordinator.origin = nil
            onCancel()
        default:
            break
        }
    }
}
