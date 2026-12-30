// AVPlayer 与 AVPlayerLayer 还没标 Sendable；这里的一切都只在主线程上用。
@preconcurrency import AVFoundation
import OneBoxDesign
import SwiftUI
import UIKit

/// PlacesPlayerStageView 把 UIKit 的播放舞台（`PlacesPlayerStageController`）放进 SwiftUI。
/// 舞台只创建一次；SwiftUI 状态变化时只经 `update` 同步播放器、画的内容与外面的事件，不重建正在缩放或拖动的画面。
struct PlacesPlayerStageView: UIViewControllerRepresentable {
    let item: MediaItem
    let player: AVPlayer?
    let sourceFrame: (String) -> CGRect?
    let events: PlacesPlayerStageController.Events
    let regions: ChromeRegions
    let chrome: AnyView

    func makeUIViewController(context: Context) -> PlacesPlayerStageController {
        PlacesPlayerStageController(
            item: item, player: player, sourceFrame: sourceFrame, events: events, regions: regions, chrome: chrome)
    }

    func updateUIViewController(_ controller: PlacesPlayerStageController, context: Context) {
        controller.update(player: player, sourceFrame: sourceFrame, events: events, regions: regions, chrome: chrome)
    }
}

/// PlacesPlayerStageController 是视频播放器的 UIKit 舞台：黑底、可缩放的视频画面与往下拖回网格的手势都在这里。
///
/// 缩放照详情页用的 `ViewerZoomScrollView`：捏合、放大后平移、回弹与居中都用 `UIScrollView` 自带的那套。
/// 没放大时往下拖，手指直接改视频画面的 bounds 与 center（复用 `ViewerGeometry.dragPose` 的姿态与阈值），
/// 黑底换成详情页的浅色画布并随拖动淡出、控制条跟着淡出，屏幕后面就是详情舞台藏起来之后露出的网格；松手过阈值就飞回网格里的那一格
/// （复用 `ViewerGeometry.flightAnchor` 与 `ViewerTiming.close`），没到就弹回。往上拖、横着拖都不关，松手弹回。
///
/// SwiftUI 只画控制条、载入中与失败提示，装进 `ChromeContainerView`，只在 `ChromeRegions` 登记过的几块里接收触摸。
final class PlacesPlayerStageController: UIViewController, UIGestureRecognizerDelegate {
    /// Events 是播放器舞台向外报告的事。
    struct Events {
        /// togglePlayback 在点视频画面时调用：播放或暂停。
        let togglePlayback: () -> Void
        /// close 在点右上角 ✕ 或读屏的「返回」时调用：关掉播放器回到详情页。
        let close: () -> Void
        /// dismissToGrid 在往下拖的收起动画走完之后调用：连详情页一起关掉回到网格。
        let dismissToGrid: () -> Void
        /// setUnderlayHidden 在往下拖开始时藏起下面的详情舞台（让网格透出来），弹回后再恢复。
        let setUnderlayHidden: (Bool) -> Void
    }

    private enum Phase {
        case idle
        case dragging
        /// settling：松手后弹回静止位置。
        case settling
        /// closing：松手后正在飞回网格。
        case closing
    }

    /// DragBase 是手指落下那一刻的样子：拖动的位移都相对它算。
    private struct DragBase {
        let rect: CGRect
        let scrimAlpha: CGFloat
        let chromeAlpha: CGFloat
    }

    private let item: MediaItem
    private let scrim = UIView()
    /// dragBackdrop 是往下拖时替换黑底的浅色画布（与详情页一样取 `Token.canvas`，浅色下白、深色下黑），
    /// 随拖动一起淡出，透出后面的网格；静止播放时它透明，看到的仍是黑底。
    private let dragBackdrop = UIView()
    private let videoView: PlacesPlayerContainerView
    private let zoomScroll: ViewerZoomScrollView
    private let surfaceProbe = UIView()
    private let chromeHost: UIHostingController<AnyView>
    private let chromeContainer = ChromeContainerView()
    private let panRecognizer = UIPanGestureRecognizer()

    private var player: AVPlayer?
    private var hasPlayer = false
    private var events: Events
    private var sourceFrame: (String) -> CGRect?
    private var regions: ChromeRegions
    private var phase: Phase = .idle
    private var axis: ViewerGeometry.DragAxis?
    private var dragBase: DragBase?
    private var animators: [UIViewPropertyAnimator] = []
    private var laidOutSize: CGSize = .zero

    init(
        item: MediaItem, player: AVPlayer?, sourceFrame: @escaping (String) -> CGRect?,
        events: Events, regions: ChromeRegions, chrome: AnyView
    ) {
        self.item = item
        self.player = player
        self.sourceFrame = sourceFrame
        self.events = events
        self.regions = regions
        let video = PlacesPlayerContainerView()
        videoView = video
        zoomScroll = ViewerZoomScrollView(content: video)
        chromeHost = UIHostingController(rootView: chrome)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        scrim.backgroundColor = ViewerPalette.scrim
        scrim.alpha = 1
        view.addSubview(scrim)

        dragBackdrop.backgroundColor = ViewerPalette.backdrop
        dragBackdrop.alpha = 0
        view.addSubview(dragBackdrop)

        zoomScroll.isHidden = true
        zoomScroll.frame = view.bounds
        view.addSubview(zoomScroll)

        // 读屏与界面测试把「视频画面」认成按长宽比摆好的那块矩形，而不是整屏：
        // 捏合手指都落在画面上，不会碰到屏幕上下两端的控件。
        surfaceProbe.isUserInteractionEnabled = false
        surfaceProbe.backgroundColor = .clear
        surfaceProbe.accessibilityIdentifier = "places.player.surface"
        surfaceProbe.accessibilityLabel = PlacesCopy.video
        surfaceProbe.accessibilityTraits = [.startsMediaSession]
        surfaceProbe.isHidden = true
        view.addSubview(surfaceProbe)

        chromeContainer.regions = regions
        chromeContainer.alpha = 1
        addChild(chromeHost)
        chromeHost.safeAreaRegions = []
        chromeHost.view.backgroundColor = .clear
        chromeContainer.addSubview(chromeHost.view)
        view.addSubview(chromeContainer)
        chromeHost.didMove(toParent: self)

        panRecognizer.addTarget(self, action: #selector(handlePan(_:)))
        panRecognizer.maximumNumberOfTouches = 1
        panRecognizer.delegate = self
        view.addGestureRecognizer(panRecognizer)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.delegate = self
        view.addGestureRecognizer(tap)

        applyPlayerState()
        refreshSurfaceAccessibility()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scrim.frame = view.bounds
        dragBackdrop.frame = view.bounds
        zoomScroll.frame = view.bounds
        chromeContainer.frame = view.bounds
        chromeHost.view.frame = chromeContainer.bounds
        guard view.bounds.size != laidOutSize, view.bounds.width > 0 else { return }
        laidOutSize = view.bounds.size
        guard phase == .idle, hasPlayer else { return }
        prepareZoom()
    }

    // MARK: 来自 SwiftUI 的更新

    /// update 同步 SwiftUI 一侧的状态：播放器、滚出去的事件、控件登记的位置与控件层的内容。每次都按差异处理，重复调用无副作用。
    func update(
        player newPlayer: AVPlayer?, sourceFrame newSourceFrame: @escaping (String) -> CGRect?,
        events newEvents: Events, regions newRegions: ChromeRegions, chrome newChrome: AnyView
    ) {
        sourceFrame = newSourceFrame
        events = newEvents
        regions = newRegions
        chromeContainer.regions = newRegions
        chromeHost.rootView = newChrome
        guard newPlayer !== player else { return }
        player = newPlayer
        applyPlayerState()
    }

    /// applyPlayerState 在静止态把播放器的有无同步到画面层：读到长度才显示画面，换播放器时重摆缩放内容。
    /// 正在拖或弹回途中到来的变化先记下，等回到静止态再一并处理。
    private func applyPlayerState() {
        guard phase == .idle else { return }
        videoView.playerLayer.player = player
        let has = player != nil
        guard has != hasPlayer else { return }
        hasPlayer = has
        zoomScroll.isHidden = !has
        if has {
            prepareZoom()
        } else {
            zoomScroll.resetZoom()
        }
        refreshSurfaceAccessibility()
    }

    private func refreshSurfaceAccessibility() {
        surfaceProbe.isAccessibilityElement = hasPlayer
        surfaceProbe.isHidden = !hasPlayer
        surfaceProbe.accessibilityTraits = hasPlayer ? [.startsMediaSession] : []
        if hasPlayer, view.bounds.width > 0, view.bounds.height > 0 {
            surfaceProbe.frame = ViewerGeometry.fit(aspect: item.aspect, in: view.bounds.size)
        }
    }

    /// prepareZoom 把视频画面摆成按长宽比完整放下的矩形，居中在屏幕里；放大之后画面能向屏幕四周展开。
    private func prepareZoom() {
        guard hasPlayer, phase == .idle, view.bounds.width > 0, view.bounds.height > 0 else { return }
        let fit = ViewerGeometry.fit(aspect: item.aspect, in: view.bounds.size)
        zoomScroll.frame = view.bounds
        zoomScroll.prepare(restSize: fit.size)
        surfaceProbe.frame = fit
    }

    // MARK: 手势

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panRecognizer {
            return phase == .idle && !zoomScroll.isTransformed && !zoomScroll.isZoomed && !zoomScroll.isPinching
        }
        return phase == .idle
    }

    /// 落在控件层（关闭键、进度条、控制条、错误提示）上的触摸归它们自己，舞台的单击与拖动都不要。
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let touched = touch.view else { return true }
        return !touched.isDescendant(of: chromeContainer)
    }

    @objc private func handleTap() {
        guard phase == .idle, hasPlayer, !zoomScroll.isPinching else { return }
        events.togglePlayback()
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: view)
        switch recognizer.state {
        case .began:
            beginDrag()
            updateDrag(translation)
        case .changed:
            updateDrag(translation)
        case .ended:
            endDrag(translation, velocity: recognizer.velocity(in: view))
        case .cancelled, .failed:
            endDrag(translation, velocity: .zero)
        default:
            break
        }
    }

    private func beginDrag() {
        guard phase == .idle else { return }
        phase = .dragging
        axis = nil
        if hasPlayer { zoomScroll.beginPresentationDrag() }
        let rest = ViewerGeometry.fit(aspect: item.aspect, in: view.bounds.size)
        dragBase = DragBase(rect: rest, scrimAlpha: scrim.alpha, chromeAlpha: chromeContainer.alpha)
        events.setUnderlayHidden(true)
    }

    private func updateDrag(_ point: CGPoint) {
        guard phase == .dragging, let base = dragBase else { return }
        let translation = CGSize(width: point.x, height: point.y)
        if axis == nil { axis = ViewerGeometry.lockedAxis(for: translation) }
        guard axis == .vertical else { return }
        let pose = ViewerGeometry.dragPose(from: base.rect, translation: translation)
        if hasPlayer { place(videoView, pose.rect) }
        if translation.height > 0 {
            // 往下拖时黑底换成详情页那种浅色画布再淡出，与图片详情下滑时一样是白色透明过渡，不再是黑底变暗。
            scrim.alpha = 0
            dragBackdrop.alpha = base.scrimAlpha * pose.backdropAlpha
        } else {
            // 往上拖不关闭，背景保持原来的黑底。
            scrim.alpha = base.scrimAlpha
            dragBackdrop.alpha = 0
        }
        chromeContainer.alpha = base.chromeAlpha * pose.chromeAlpha
    }

    private func endDrag(_ point: CGPoint, velocity: CGPoint) {
        guard phase == .dragging else { return }
        let locked = axis
        axis = nil
        dragBase = nil
        switch locked {
        case .vertical:
            if ViewerGeometry.dismisses(translation: point.y, velocity: velocity.y) {
                dismiss(velocity: velocity.y)
            } else {
                snapBack()
            }
        case .horizontal, .none:
            snapBack()
        }
    }

    private func snapBack() {
        phase = .settling
        let rest = ViewerGeometry.fit(aspect: item.aspect, in: view.bounds.size)
        let restore = { [weak self] in
            guard let self else { return }
            if self.hasPlayer { self.place(self.videoView, rest) }
            self.scrim.alpha = 1
            self.dragBackdrop.alpha = 0
            self.chromeContainer.alpha = 1
        }
        if UIAccessibility.isReduceMotionEnabled {
            restore()
            finishSnapBack()
            return
        }
        animate(
            ViewerTiming.snapBack, restore,
            completion: { [weak self] position in
                guard let self, position == .end, phase == .settling else { return }
                self.finishSnapBack()
            })
    }

    private func finishSnapBack() {
        phase = .idle
        zoomScroll.endPresentationDrag()
        applyPlayerState()
        if hasPlayer { prepareZoom() }
        events.setUnderlayHidden(false)
    }

    /// dismiss 是松手过阈值后的收起：有画面时把它飞回网格里的那一格（没有那一格就缩小淡出），浅色画布与控制条淡出；走完通知外面连详情页一起关掉。
    /// 还在载入或失败时没有画面，黑底与提示淡出之后直接收回网格。
    private func dismiss(velocity: CGFloat) {
        phase = .closing
        chromeContainer.isUserInteractionEnabled = false
        let finish: (UIViewAnimatingPosition) -> Void = { [weak self] position in
            guard position == .end else { return }
            self?.events.dismissToGrid()
        }
        if !hasPlayer {
            fade(
                { [weak self] in
                    self?.scrim.alpha = 0
                    self?.dragBackdrop.alpha = 0
                    self?.chromeContainer.alpha = 0
                }, completion: finish)
            return
        }
        let fit = ViewerGeometry.fit(aspect: item.aspect, in: view.bounds.size)
        let source = flightSourceRect()
        let target = ViewerGeometry.flightAnchor(source: source, fit: fit)
        let fromY = videoView.center.y
        if UIAccessibility.isReduceMotionEnabled {
            fade(
                { [weak self] in
                    self?.videoView.alpha = 0
                    self?.scrim.alpha = 0
                    self?.dragBackdrop.alpha = 0
                    self?.chromeContainer.alpha = 0
                }, completion: finish)
            return
        }
        let initial = ViewerGeometry.releaseVelocity(fingerVelocity: velocity, from: fromY, to: target.midY)
        animate(
            ViewerTiming.close, velocity: initial,
            {
                self.place(self.videoView, target)
                if source == nil { self.videoView.alpha = 0 }
            }, completion: finish)
        fade {
            self.scrim.alpha = 0
            self.dragBackdrop.alpha = 0
            self.chromeContainer.alpha = 0
        }
    }

    // MARK: 画面与控制

    /// place 把视频画面摆到某个矩形：只设 `bounds` 与 `center`，缩放与飞回网格时画面随框裁满。
    private func place(_ target: UIView, _ rect: CGRect) {
        target.bounds = CGRect(origin: .zero, size: rect.size)
        target.center = CGPoint(x: rect.midX, y: rect.midY)
    }

    /// flightSourceRect 是视频在网格里的那一格的屏幕位置，换算到舞台的坐标里；不在屏幕上就是 nil。
    private func flightSourceRect() -> CGRect? {
        guard let frame = sourceFrame(item.id) else { return nil }
        return ViewerGeometry.flightSource(view.convert(frame, from: nil), in: view.bounds.size)
    }

    // MARK: 动画

    @discardableResult
    private func animate(
        _ spring: ViewerTiming.Spring, velocity: Double = 0, _ animations: @escaping () -> Void,
        completion: ((UIViewAnimatingPosition) -> Void)? = nil
    ) -> UIViewPropertyAnimator {
        let timing = UISpringTimingParameters(
            duration: spring.duration, bounce: spring.bounce, initialVelocity: CGVector(dx: velocity, dy: velocity))
        let animator = UIViewPropertyAnimator(duration: spring.duration, timingParameters: timing)
        animator.addAnimations(animations)
        run(animator, completion: completion)
        return animator
    }

    @discardableResult
    private func fade(
        _ animations: @escaping () -> Void, completion: ((UIViewAnimatingPosition) -> Void)? = nil
    ) -> UIViewPropertyAnimator {
        let animator = UIViewPropertyAnimator(duration: ViewerTiming.fadeDuration, curve: .easeOut)
        animator.addAnimations(animations)
        run(animator, completion: completion)
        return animator
    }

    private func run(_ animator: UIViewPropertyAnimator, completion: ((UIViewAnimatingPosition) -> Void)?) {
        animators.append(animator)
        animator.addCompletion { [weak self, weak animator] position in
            MainActor.assumeIsolated {
                self?.animators.removeAll { $0 === animator }
                completion?(position)
            }
        }
        animator.startAnimation()
    }
}
