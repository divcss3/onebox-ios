import SwiftUI
import UIKit

/// MapTouchSurface 是地图上方一层透明的触摸面：把每一根手指的按下、移动、抬起原样交给 `MapPickerModel` 的指针接口，
/// 点选、单指拖动、双指捏合怎么判断都在模型里，这里不做解释。
///
/// 页面是一个纵向滚动的 `ScrollView`，手指落在地图上、一动就会被滚动抢走。所以触摸要交给一个手势识别器：它在手指按下的那一刻就进入「已开始」，
/// 滚动视图的拖动手势要等手指动起来才会开始，到那时这根手指已经归地图了，页面只在地图之外才滚。
/// （做成 `UIControl` 不行：滚动视图对控件上的触摸只是不去取消，照样滚。）
struct MapTouchSurface: UIViewRepresentable {
    let model: MapPickerModel

    func makeUIView(context: Context) -> MapSurfaceView {
        let view = MapSurfaceView()
        view.model = model
        return view
    }

    func updateUIView(_ view: MapSurfaceView, context: Context) {
        view.model = model
    }
}

/// MapSurfaceView 是 `MapTouchSurface` 的 UIKit 视图。
final class MapSurfaceView: UIView {
    weak var model: MapPickerModel?

    override init(frame: CGRect) {
        super.init(frame: frame)
        // 捏合要两根手指同时按着；默认只认第一根。
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        // 读屏的行为（标签、操作、缩放）由外面的 SwiftUI 视图说明，这一层只管触摸。
        isAccessibilityElement = false
        let recognizer = PointerRecognizer()
        recognizer.pointer = { [weak self] event, touch in self?.deliver(event, touch) }
        addGestureRecognizer(recognizer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// pointerID 给一根手指一个整数编号：手指在按下到抬起之间是同一个 `UITouch` 对象，抬起之后编号随它作废，重复了也不要紧。
    private func pointerID(_ touch: UITouch) -> Int {
        ObjectIdentifier(touch).hashValue
    }

    /// offset 是手指相对地图正中的位置（右和下为正），模型里的一切位置都按这个口径。
    private func offset(_ touch: UITouch) -> MapPixel {
        let point = touch.location(in: self)
        return MapPixel(x: point.x - bounds.midX, y: point.y - bounds.midY)
    }

    private func deliver(_ event: PointerRecognizer.Event, _ touch: UITouch) {
        let id = pointerID(touch)
        switch event {
        case .down: model?.pointerDown(id: id, at: offset(touch))
        case .moved: model?.pointerMoved(id: id, to: offset(touch))
        case .up: model?.pointerUp(id: id, at: offset(touch))
        case .cancelled: model?.pointerCancelled(id: id)
        }
    }
}

/// PointerRecognizer 把手指的按下、移动、抬起原样报出去，并在第一根手指落下时就宣布「已开始」，不等手指动起来。
final class PointerRecognizer: UIGestureRecognizer {
    enum Event { case down, moved, up, cancelled }

    var pointer: ((Event, UITouch) -> Void)?
    /// held 是现在按在地图上的手指；全部抬起，这一轮手势才结束。
    private var held: Set<ObjectIdentifier> = []

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        // 触摸照常也送给视图本身，识别器不拦、不延迟。
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible { state = .began }
        for touch in touches {
            held.insert(ObjectIdentifier(touch))
            pointer?(.down, touch)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .changed
        for touch in touches { pointer?(.moved, touch) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            held.remove(ObjectIdentifier(touch))
            pointer?(.up, touch)
        }
        if held.isEmpty { state = .ended }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            held.remove(ObjectIdentifier(touch))
            pointer?(.cancelled, touch)
        }
        if held.isEmpty { state = .cancelled }
    }

    override func reset() {
        held.removeAll()
    }
}
