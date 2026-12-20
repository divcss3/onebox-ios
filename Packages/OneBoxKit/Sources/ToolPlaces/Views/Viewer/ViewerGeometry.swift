import CoreGraphics
import Foundation

/// ViewerGeometry 是详情页里与布局、拖动判定有关的纯算术：不碰 UIKit 与 SwiftUI，数字都能在单元测试里直接核对。
enum ViewerGeometry {
    /// pageGap 是相邻两页之间的空隙，翻页时两张照片不会贴在一起。
    static let pageGap: CGFloat = 20
    /// 信息卡片弹出时当前页缩到的比例，与上抬的屏高比例：照片留在卡片上方的空处，不被盖住。
    static let liftScale: CGFloat = 0.86
    static let liftRise: CGFloat = 0.1

    /// DragAxis 是一次拖动认定的方向，认定之后另一个方向的位移不再起作用。
    enum DragAxis: Equatable { case horizontal, vertical }

    /// VerticalOutcome 是竖向拖动松手后的去向：往下关闭、往上弹出信息、其余弹回原位。
    enum VerticalOutcome: Equatable { case close, showInfo, snapBack }

    /// HorizontalOutcome 是横向拖动松手后的去向：翻到下一张、上一张，或留在原页。
    enum HorizontalOutcome: Equatable { case next, previous, stay }

    /// DragPose 是竖向拖动时大图的矩形，与背景、控件此刻该有的透明度。
    struct DragPose: Equatable {
        let rect: CGRect
        let backdropAlpha: CGFloat
        let chromeAlpha: CGFloat
    }

    // MARK: 页的位置

    /// fit 是长宽比为 `aspect` 的图在 `size` 里完整放下、居中的矩形。
    static func fit(aspect: Double, in size: CGSize) -> CGRect {
        let boxAspect = size.width / size.height
        let width = aspect > boxAspect ? size.width : size.height * aspect
        let height = aspect > boxAspect ? size.width / aspect : size.height
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    /// restRect 是第 `offset` 页（相对当前页，-1 是上一张）静止时的矩形：当前页完整放进屏幕居中，
    /// 邻页各隔一个屏宽加空隙；`lifted` 时只有当前页缩小并上抬，邻页不动。
    static func restRect(aspect: Double, in size: CGSize, offset: Int, lifted: Bool) -> CGRect {
        var rect = fit(aspect: aspect, in: size)
        if lifted && offset == 0 {
            rect = rect.scaled(liftScale).offsetBy(dx: 0, dy: -size.height * liftRise)
        }
        return rect.offsetBy(dx: CGFloat(offset) * (size.width + pageGap), dy: 0)
    }

    /// pageWindow 是同时摆在场上的页：当前页与前后各一张，两头收窄。其余的页不造视图，翻过去才造。
    static func pageWindow(around index: Int, count: Int) -> ClosedRange<Int> {
        let upper = max(0, min(count - 1, index + 1))
        return min(upper, max(0, index - 1))...upper
    }

    // MARK: 飞行的起点与终点

    /// flightSource 是照片飞出、飞回的网格格子；格子不在屏幕上（滚走了、没有记录、尺寸为空）就返回 nil。
    /// 露出一半的格子照样算：用户看得到它，照片就该往那里飞。
    static func flightSource(_ frame: CGRect?, in size: CGSize) -> CGRect? {
        guard let frame, !frame.isEmpty, frame.intersects(CGRect(origin: .zero, size: size)) else { return nil }
        return frame
    }

    /// flightAnchor 是照片飞行时「小的那一头」：有来源就是网格里的格子，没有就是大图自己缩到 60% 的位置（同时淡入淡出）。
    static func flightAnchor(source: CGRect?, fit: CGRect) -> CGRect {
        source ?? fit.scaled(0.6)
    }

    // MARK: 拖动

    /// dismissFraction 是往下拖了多远（0…1），拖满 320 pt 到 1。
    static func dismissFraction(for height: CGFloat) -> CGFloat {
        max(0, min(height / 320, 1))
    }

    /// dragPose 是竖向拖动时大图的样子，`base` 是手指落下时大图的矩形：
    /// 往下 1:1 跟手并缩小（最多缩到 70%），背景随之变淡，控件淡得快五倍（拖 64 点就没了）；
    /// 往上不缩小也不变淡，位移只有手指的 0.35，手感上是「有东西拉着」。
    static func dragPose(from base: CGRect, translation: CGSize) -> DragPose {
        let fraction = dismissFraction(for: translation.height)
        let size = CGSize(width: base.width * (1 - 0.3 * fraction), height: base.height * (1 - 0.3 * fraction))
        let upward = translation.height < 0 ? translation.height * 0.35 : translation.height
        let center = CGPoint(x: base.midX + translation.width, y: base.midY + upward)
        return DragPose(
            rect: CGRect(
                x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height),
            backdropAlpha: 1 - fraction,
            chromeAlpha: 1 - min(fraction * 5, 1))
    }

    /// projectedTranslation 是手指带着速度松开后、按 UIScrollView 的正常减速还会滑到的位置：
    /// 减速率 0.998 时总滑行距离是速度的 0.499 倍（WWDC 2018「Designing Fluid Interfaces」的投影公式）。
    static func projectedTranslation(_ translation: CGFloat, velocity: CGFloat) -> CGFloat {
        translation + velocity * 0.499
    }

    /// lockedAxis 在手指挪出 8 点之后认定这次拖动的方向（哪个方向位移大就是哪个），没挪够返回 nil。
    static func lockedAxis(for translation: CGSize) -> DragAxis? {
        guard hypot(translation.width, translation.height) > 8 else { return nil }
        return abs(translation.width) > abs(translation.height) ? .horizontal : .vertical
    }

    /// dismisses 判断「往下拖关闭」这一路：位移或预测落点够远才算数，且方向朝下；往上拖、往上甩都不算。
    static func dismisses(translation: CGFloat, velocity: CGFloat) -> Bool {
        translation > 0 && (translation > 130 || projectedTranslation(translation, velocity: velocity) > 360)
    }

    /// verticalOutcome 判断竖向拖动松手后的去向：位移或预测落点够远才算数，
    /// 且方向要与位移同侧——停在起点下方时往上甩不算「弹信息」。
    static func verticalOutcome(translation: CGFloat, velocity: CGFloat) -> VerticalOutcome {
        if dismisses(translation: translation, velocity: velocity) { return .close }
        let projected = projectedTranslation(translation, velocity: velocity)
        if translation < 0 && (translation < -60 || projected < -240) { return .showInfo }
        return .snapBack
    }

    /// horizontalOutcome 判断横向拖动松手后翻不翻页：拖过四分之一页宽，或预测落点过半页宽；第一张与最后一张不能再翻。
    static func horizontalOutcome(
        translation: CGFloat, velocity: CGFloat, width: CGFloat, hasPrevious: Bool, hasNext: Bool
    ) -> HorizontalOutcome {
        let projected = projectedTranslation(translation, velocity: velocity)
        if (translation < -width * 0.25 || projected < -width * 0.5) && hasNext { return .next }
        if (translation > width * 0.25 || projected > width * 0.5) && hasPrevious { return .previous }
        return .stay
    }

    /// pagerShift 是整排页面此刻的横向位移：第一张再往右、最后一张再往左拖有阻尼，手感上「到头了」。
    static func pagerShift(for translation: CGFloat, atFirst: Bool, atLast: Bool) -> CGFloat {
        (atFirst && translation > 0) || (atLast && translation < 0) ? translation * 0.35 : translation
    }

    /// releaseVelocity 把松手时的速度（点/秒）按剩余距离换算成弹簧的归一化初速度：
    /// 正值朝目标、负值继续远离目标；目标与当前位置太近时返回 0，特别快的甩动封顶，免得飞出屏幕。
    static func releaseVelocity(fingerVelocity: CGFloat, from: CGFloat, to: CGFloat) -> Double {
        let remaining = to - from
        guard abs(remaining) > 1 else { return 0 }
        return Double(max(-6, min(6, fingerVelocity / remaining)))
    }
}

/// ViewerTiming 是详情页出现、关闭与松手的节奏，按系统「照片」的录屏逐帧对齐：
/// 弹簧的 duration 是 `UISpringTimingParameters(duration:bounce:)` 的体感时长（与 SwiftUI 的 `spring(duration:)` 同义），
/// 比观感上的总时长略短，0.26 与 0.24 对出来的打开与收起曲线和系统最接近；
/// 飞行的弹簧都不过冲，背景与控件 0.18 秒就淡完，焦点留在照片上。
enum ViewerTiming {
    struct Spring: Equatable {
        let duration: TimeInterval
        let bounce: Double
    }

    /// open 与 close 是照片从网格飞出与飞回；snapBack 是拖得不够远松手后回到原位。
    static let open = Spring(duration: 0.26, bounce: 0)
    static let close = Spring(duration: 0.24, bounce: 0)
    static let snapBack = Spring(duration: 0.28, bounce: 0)
    /// paging 是松手后翻页或留在原页；lift 是信息卡片弹出与收起时当前页的上抬缩小，两者都带一点点回弹。
    static let paging = Spring(duration: 0.38, bounce: 0.1)
    static let lift = Spring(duration: 0.34, bounce: 0.1)
    /// jump 是点缩略图条直接跳到某一张时整排页面的滑动，也是沉浸态背景与控件的渐变。
    static let jump = Spring(duration: 0.3, bounce: 0)
    /// fadeDuration 是背景与控件的淡入淡出（缓出），不跟照片的弹簧共用时长。
    static let fadeDuration: TimeInterval = 0.18
}

extension CGRect {
    /// scaled 以中心为不动点把矩形缩放 `factor` 倍。
    func scaled(_ factor: CGFloat) -> CGRect {
        CGRect(
            x: midX - width * factor / 2, y: midY - height * factor / 2, width: width * factor, height: height * factor)
    }
}
