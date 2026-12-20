import UIKit

/// ViewerZoomScrollView 是详情页与播放器共用的缩放滚动视图：捏合、放大后的平移、到边回弹与居中都用
/// `UIScrollView` 自带的缩放，不自己算倍数与偏移。
///
/// 缩放的内容（图片或视频画面）由 `prepare(restSize:)` 摆到屏幕正中：内容比屏幕小时居中，放大后按内容大小滚动，
/// 不会平移到内容之外的空白。1 倍时它自己的平移关掉，让外面的舞台接手单指拖动（翻页、下滑关闭、弹信息）；
/// 放大后才由它平移。播放器往下拖时要亲手摆内容的位置，用 `beginPresentationDrag()` / `endPresentationDrag()` 交接。
final class ViewerZoomScrollView: UIScrollView, UIScrollViewDelegate {
    /// maximumZoomScale 与系统相册接近，够看清 2560 px 展示图与 1080p 视频的细节。
    static let maximumZoomScale: CGFloat = 3

    private static let zoomEpsilon: CGFloat = 0.01

    /// content 是被缩放的那块内容（图片或视频画面），显示方式由用的人设。
    let content: UIView
    /// onTransformedChanged 在「正在捏合或不在 1 倍」变化时回报：详情页据此藏起底层的大图，播放器据此让外面的单指拖动让路。
    var onTransformedChanged: ((Bool) -> Void)?
    /// isZoomed 表示已经放大（大于 1 倍）：外面据此让路，放大时的平移归这里。
    var isZoomed: Bool { zoomScale > minimumZoomScale + Self.zoomEpsilon }
    /// isPinching 表示手指正在捏合；捏到 1 倍以下回弹的过程中也算。
    private(set) var isPinching = false
    /// isTransformed 是所有「不该让外面的单指拖动抢走」的时刻：正在捏合、不在 1 倍。
    private(set) var isTransformed = false

    private var isPresentingDrag = false

    init(content: UIView) {
        self.content = content
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = Self.maximumZoomScale
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        delaysContentTouches = false
        addSubview(content)
        panGestureRecognizer.isEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    /// prepare 把内容摆成 `restSize` 大小、屏幕正中并回到 1 倍；换页、转屏与每次进入静止态时调用。
    func prepare(restSize: CGSize) {
        guard !isPresentingDrag else { return }
        setZoomScale(minimumZoomScale, animated: false)
        contentOffset = .zero
        content.frame = CGRect(origin: .zero, size: restSize)
        contentSize = restSize
        centerContent()
        syncState()
    }

    /// resetZoom 回到 1 倍并把内容摆回居中；没有放大时什么也不做。
    func resetZoom() {
        guard zoomScale != minimumZoomScale || isPinching else { return }
        setZoomScale(minimumZoomScale, animated: false)
        contentOffset = .zero
        isPinching = false
        centerContent()
        syncState()
    }

    /// beginPresentationDrag 把内容交给调用方亲手摆（播放器往下拖、飞回网格时直接改它的 bounds 与 center）：
    /// 这期间滚动视图不管居中与缩放，捏合和它自己的平移都关掉。
    func beginPresentationDrag() {
        guard !isPresentingDrag else { return }
        isPresentingDrag = true
        setZoomScale(minimumZoomScale, animated: false)
        contentOffset = .zero
        pinchGestureRecognizer?.isEnabled = false
        panGestureRecognizer.isEnabled = false
        syncState()
    }

    /// endPresentationDrag 把内容交还给滚动视图；调用方摆回静止位置后再调 `prepare(restSize:)`。
    func endPresentationDrag() {
        guard isPresentingDrag else { return }
        isPresentingDrag = false
        pinchGestureRecognizer?.isEnabled = true
        syncState()
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        isPinching = true
        syncState()
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !isPresentingDrag else { return }
        centerContent()
        syncState()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        isPinching = false
        centerContent()
        syncState()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !isPresentingDrag else { return }
        centerContent()
    }

    // MARK: 私有

    /// centerContent 在内容比屏幕小时把它摆在正中，放大后按内容大小摆正，滚动范围才正好盖住内容。
    private func centerContent() {
        let size = contentSize
        guard bounds.width > 0, bounds.height > 0, size.width > 0, size.height > 0 else { return }
        let offsetX = max((bounds.width - size.width) * 0.5, 0)
        let offsetY = max((bounds.height - size.height) * 0.5, 0)
        content.center = CGPoint(x: size.width * 0.5 + offsetX, y: size.height * 0.5 + offsetY)
    }

    /// syncState 按此刻的倍数开关自己的平移，并在「是否正在变形」变了时通知外面。
    private func syncState() {
        let transformed =
            isPinching || zoomScale > minimumZoomScale + Self.zoomEpsilon
            || zoomScale < minimumZoomScale - Self.zoomEpsilon
        if transformed != isTransformed {
            isTransformed = transformed
            onTransformedChanged?(transformed)
        }
        guard !isPresentingDrag else { return }
        let wantsPan = zoomScale > minimumZoomScale + Self.zoomEpsilon
        if panGestureRecognizer.isEnabled != wantsPan {
            panGestureRecognizer.isEnabled = wantsPan
        }
    }
}
