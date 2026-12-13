import SwiftUI
import UIKit

/// FundHorizontalPan 只认横向为主的单指拖动，给竖向滚动的基金页里的累计收益图用。
/// 与 `ToolBinance` 里的 `HorizontalPan` 逻辑相同，但不能跨目标依赖，所以各放一份。
struct FundHorizontalPan: UIGestureRecognizerRepresentable {
    /// onChange 在拖动过程中给出手指在这个视图自己的坐标里的位置，与自起手以来的横向位移。
    let onChange: @MainActor (CGPoint, CGFloat) -> Void
    let onEnd: @MainActor () -> Void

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
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            // `recognizer.view` 不是图自己的那块视图，`location(in:)` 量出来的坐标对不上画图区；
            // 经转换器取 SwiftUI 视图自己的坐标。位移与原点无关，直接用识别器的。
            let local: CGPoint? = context.converter.localLocation
            guard let local else { return }
            onChange(local, recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled, .failed:
            onEnd()
        default:
            break
        }
    }
}
