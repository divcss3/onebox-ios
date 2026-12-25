/// ZoomState 是放大查看一张截图时的几条规则：倍数范围、双击与读屏调节一次的目标倍数、算不算放大。
/// 真正的捏合缩放、放大后的平移与回弹交给 `UIScrollView`，这里只留纯规则，给滚动视图和单元测试共用。
struct ZoomState {
    /// maxScale 是放到最大的倍数：原图有 1920×1080，手机上放到五倍已足够看清车牌上的字。
    static let maxScale = 5.0
    /// doubleTapScale 是双击放大到的倍数。
    static let doubleTapScale = 2.5
    /// zoomedThreshold 用来过滤浮点误差：大于它才算放大着，此时才接管单指拖动、停用横向翻页。
    static let zoomedThreshold = 1.001

    static func isZoomed(_ scale: Double) -> Bool {
        scale > zoomedThreshold
    }

    /// doubleTapTarget 双击之后到几倍：没放大就放大到固定倍数，放大了就复原。
    static func doubleTapTarget(from scale: Double) -> Double {
        isZoomed(scale) ? 1 : doubleTapScale
    }

    /// stepped 是读屏上下调节一次后的倍数，夹在 1 到上限之间。
    static func stepped(_ scale: Double, by delta: Double) -> Double {
        min(maxScale, max(1, scale + delta))
    }
}
