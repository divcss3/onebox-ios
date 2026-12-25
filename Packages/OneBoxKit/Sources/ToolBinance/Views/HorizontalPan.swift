import SwiftUI
import UIKit

/// HorizontalPan 是只认横向为主的单指拖动，用在竖向滚动的页面里的图上：竖着划的手指它不接，页面照常滚。
/// 用 SwiftUI 的 `DragGesture` 做不到这一点：它一旦挂在滚动视图的内容上，手指落在图上的竖向滚动就被它截走了；
/// UIKit 的拖动手势能在起手时看一眼方向、决定要不要开始（`gestureRecognizerShouldBegin`），不是横向就不开始。
/// `isEnabled` 给十字线显示着时整体停用（SwiftUI 更新时同步给识别器）。
struct HorizontalPan: UIGestureRecognizerRepresentable {
    /// onChange 在拖动过程中给出手指自起手以来向右移了多少点（向左是负的）。
    let onChange: @MainActor (CGFloat) -> Void
    /// onEnd 在拖动结束（抬手、被打断）时调用一次。
    let onEnd: @MainActor () -> Void
    var isEnabled = true

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            onChange(recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled, .failed:
            onEnd()
        default:
            break
        }
    }
}
