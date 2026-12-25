import SwiftUI
import UIKit

/// CrosshairPress 是 K 线图上触发并移动十字线的长按手势：按住 `holdDuration`（0.4 秒）才成立，
/// 成立前手指移动超过约 10 点就失败，把拖动交还给外层滚动视图（下拉关闭弹层与滚动照常）；
/// 成立后手指在图上跟手移动位置，松手交给调用方延后收起；系统打断算取消。
struct CrosshairPress: UIGestureRecognizerRepresentable {
    /// holdDuration 是按多久触发十字线。
    static let holdDuration: TimeInterval = 0.4
    /// onBegin 在长按成立时给出这个视图自己的坐标；返回假（比如落在绘图区外）就当没成立，后续移动与收尾都不再报。
    let onBegin: @MainActor (CGPoint) -> Bool
    let onChange: @MainActor (CGPoint) -> Void
    let onEnd: @MainActor () -> Void
    let onCancel: @MainActor () -> Void

    final class Coordinator: NSObject {
        var active = false
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = Self.holdDuration
        press.allowableMovement = 10
        return press
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let coordinator = context.coordinator
        switch recognizer.state {
        case .began:
            let local: CGPoint? = context.converter.localLocation
            if let local {
                coordinator.active = onBegin(local)
            } else {
                coordinator.active = false
            }
        case .changed:
            let local: CGPoint? = context.converter.localLocation
            if coordinator.active, let local {
                onChange(local)
            }
        case .ended:
            guard coordinator.active else { return }
            coordinator.active = false
            onEnd()
        case .cancelled, .failed:
            guard coordinator.active else { return }
            coordinator.active = false
            onCancel()
        default:
            break
        }
    }
}
