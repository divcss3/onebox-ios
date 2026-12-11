import CoreGraphics

/// ZoomState 是放大查看一张图的状态：缩放倍数与平移量（点，相对居中）。
/// 手势在视图里，数学在这里：倍数夹在 1 到上限之间、平移不能把图拖出框外留下空白，没有放大时图就居中。
struct ZoomState: Equatable {
    /// maxScale 是放到最大的倍数：原图有 1920×1080，手机上放到五倍已足够看清车牌上的字。
    static let maxScale = 5.0
    /// doubleTapScale 是双击放大到的倍数。
    static let doubleTapScale = 2.5

    private(set) var scale = 1.0
    private(set) var offset = CGSize.zero

    var isZoomed: Bool { scale > 1.001 }

    /// setScale 把倍数设成 `value`（夹进范围），平移跟着收一收：缩小时原来的偏移可能已经出了新的边界。
    mutating func setScale(_ value: Double, in size: CGSize) {
        scale = min(Self.maxScale, max(1, value))
        offset = Self.clamp(offset, scale: scale, in: size)
    }

    /// setOffset 把平移设成 `value`（夹进边界）。没放大时不能平移。
    mutating func setOffset(_ value: CGSize, in size: CGSize) {
        offset = Self.clamp(value, scale: scale, in: size)
    }

    /// toggle 是双击：没放大就放大到 `doubleTapScale`，放大了就复原。
    mutating func toggle(in size: CGSize) {
        if isZoomed {
            reset()
        } else {
            setScale(Self.doubleTapScale, in: size)
        }
    }

    mutating func reset() {
        scale = 1
        offset = .zero
    }

    /// clamp 把平移夹在「放大后的图还盖得住框」的范围里：放大 s 倍之后图比框多出 `size × (s − 1)`，两边各一半。
    static func clamp(_ offset: CGSize, scale: Double, in size: CGSize) -> CGSize {
        let limitX = max(0, size.width * (scale - 1) / 2)
        let limitY = max(0, size.height * (scale - 1) / 2)
        return CGSize(
            width: min(limitX, max(-limitX, offset.width)), height: min(limitY, max(-limitY, offset.height)))
    }
}
