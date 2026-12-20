import OneBoxDesign
import SwiftUI
import UIKit

/// PhotoTransitionController 是详情页的 UIKit 舞台：背景、整排大图、播放键，和一层承载 SwiftUI 控件的透明视图都在这里。
///
/// 为什么不再用 SwiftUI 画照片的飞行：SwiftUI 的动画是每帧重算布局，手指每动一下还会让整个详情页的 `body`
/// 重新求值，在 120 Hz 的屏上主线程跟不上。这里照片是一个 `UIImageView`，飞行只改它的 `bounds` 与 `center`，
/// 由 Core Animation 在渲染服务里逐帧合成；拖动时手势直接改视图的属性，不经过 SwiftUI 的状态。
///
/// 姿态只用「矩形」描述（中心加大小，不用 transform）：飞行的起点是网格里的方格、终点是完整的大图，
/// 二者长宽比不同，`bounds` 变化时图按「居中裁满」自然从裁切过渡到完整，与系统「照片」一致。
final class PhotoTransitionController: UIViewController, UIGestureRecognizerDelegate {
    /// Events 是舞台向外报告的事：外面（SwiftUI 的 `PhotoViewer`）据此改自己的状态。
    struct Events {
        /// indexChanged 在翻到另一张时回报新的序号（手势翻页、读屏调节、缩略图条跳转）。
        let indexChanged: (Int) -> Void
        let toggleChrome: () -> Void
        let showInfo: () -> Void
        /// play 在点了视频封面上的播放键时调用，参数是这一张：外面据此盖上全屏播放器。
        let play: (MediaItem) -> Void
        /// willClose 在开始收起的一刻调用：外面据此收起信息卡片。
        let willClose: () -> Void
        /// didClose 在收起动画走完之后调用：外面据此撤掉覆盖层。
        let didClose: () -> Void
    }

    private enum Phase {
        /// waiting：舞台已摆好，等视图真正出现再开始飞。
        case waiting
        case opening
        case resting
        case dragging
        /// settling：松手后落回静止位置（回弹、翻页、信息卡片的上抬）。
        case settling
        case closing
    }

    /// DragBase 是手指落下那一刻的样子：拖动的位移都相对它算，这样从飞行中途接手也不会跳。
    private struct DragBase {
        let frames: [Int: CGRect]
        let backdropAlpha: CGFloat
        let chromeAlpha: CGFloat
        let playScale: CGFloat
    }

    private let items: [MediaItem]
    private let images: PlacesImages?
    private let sourceFrame: (String) -> CGRect?
    private let label: (MediaItem) -> String
    private let events: Events

    private let backdrop = UIView()
    private let scrim = UIView()
    private let playButton = ViewerPlayButton()
    private let chromeHost: UIHostingController<AnyView>
    private let chromeContainer = ChromeContainerView()
    private let zoomContent: UIImageView
    private let zoomScroll: ViewerZoomScrollView
    private let panRecognizer = UIPanGestureRecognizer()

    private var pages: [Int: PhotoPageView] = [:]
    /// animators 是正在跑的动画：被手指打断时统一冻结在当前帧。
    private var animators: [UIViewPropertyAnimator] = []

    private(set) var index: Int
    private var phase: Phase = .waiting
    private var showsInfo = false
    private var hidesChrome = false
    private var playerActive = false
    private var axis: ViewerGeometry.DragAxis?
    private var dragBase: DragBase?
    private var laidOutSize: CGSize = .zero
    /// hiddenForZoom 是被缩放里的大图盖住、暂时藏起来的那一页；缩回 1 倍或离开静止态时恢复。
    private var hiddenForZoom: PhotoPageView?

    init(
        items: [MediaItem], startIndex: Int, images: PlacesImages?, sourceFrame: @escaping (String) -> CGRect?,
        label: @escaping (MediaItem) -> String, events: Events, regions: ChromeRegions, chrome: AnyView
    ) {
        self.items = items
        self.images = images
        self.index = startIndex
        self.sourceFrame = sourceFrame
        self.label = label
        self.events = events
        chromeHost = UIHostingController(rootView: chrome)
        chromeContainer.regions = regions
        let zoomContent = UIImageView()
        zoomContent.contentMode = .scaleAspectFill
        zoomContent.clipsToBounds = true
        zoomContent.backgroundColor = .clear
        zoomContent.isUserInteractionEnabled = false
        self.zoomContent = zoomContent
        zoomScroll = ViewerZoomScrollView(content: zoomContent)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    private var size: CGSize { view.bounds.size }

    private var currentPage: PhotoPageView {
        guard let page = pages[index] else { preconditionFailure("当前页一定在窗口里") }
        return page
    }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        backdrop.backgroundColor = ViewerPalette.backdrop
        backdrop.alpha = 0
        scrim.backgroundColor = ViewerPalette.scrim
        scrim.alpha = 0
        backdrop.addSubview(scrim)
        view.addSubview(backdrop)

        playButton.alpha = 0
        playButton.isHidden = !items[index].kind.isVideo
        playButton.addAction(UIAction { [weak self] _ in self?.play() }, for: .touchUpInside)
        view.addSubview(playButton)

        // 控件由 SwiftUI 画，放在最上层；它自己管安全区（外面量好了传进来），也不该让系统替它躲键盘。
        // 装进容器里，是为了只在控件真正所在的位置接触摸（见 `ChromeRegions`）。
        addChild(chromeHost)
        chromeHost.safeAreaRegions = []
        chromeHost.view.backgroundColor = .clear
        chromeContainer.alpha = 0
        chromeContainer.addSubview(chromeHost.view)
        view.addSubview(chromeContainer)
        chromeHost.didMove(toParent: self)

        zoomScroll.isHidden = true
        zoomScroll.frame = view.bounds
        zoomScroll.onTransformedChanged = { [weak self] transformed in
            self?.zoomTransformedChanged(transformed)
        }
        view.insertSubview(zoomScroll, belowSubview: playButton)
        ensurePages()
        refreshAccessibility()

        panRecognizer.addTarget(self, action: #selector(handlePan(_:)))
        panRecognizer.maximumNumberOfTouches = 1
        panRecognizer.delegate = self
        view.addGestureRecognizer(panRecognizer)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 背景与控件层不参与动画，每次布局都直接铺满；用 frame 而不是自动调整，因为第一次布局前视图的大小是 0。
        backdrop.frame = view.bounds
        scrim.frame = backdrop.bounds
        chromeContainer.frame = view.bounds
        chromeHost.view.frame = chromeContainer.bounds
        zoomScroll.frame = view.bounds
        guard size != laidOutSize, size.width > 0 else { return }
        laidOutSize = size
        switch phase {
        case .waiting: layoutForOpening()
        case .resting:
            hideZoomOverlay()
            applyRestPoses()
            syncZoomOverlay()
        default: break
        }
    }

    /// 视图出现时才开始飞：此刻布局已定、第一帧还没画出来，起点就是用户点的那一格。
    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        beginOpening()
    }

    /// 万一系统没调 `viewIsAppearing`（它从 iOS 13 起就是稳定的，这里只是兜底），也不能让界面停在全透明。
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        beginOpening()
    }

    // MARK: 来自 SwiftUI 的更新

    /// update 同步 SwiftUI 一侧的状态：控件层的内容、是否沉浸态、信息卡片是否弹出、播放器是否盖在上面。
    /// 每次都按差异处理，重复调用无副作用。
    func update(
        chrome: AnyView, showsInfo newShowsInfo: Bool, hidesChrome newHidesChrome: Bool,
        playerActive newPlayerActive: Bool
    ) {
        chromeHost.rootView = chrome
        if newHidesChrome != hidesChrome { setChromeHidden(newHidesChrome) }
        if newShowsInfo != showsInfo { setShowsInfo(newShowsInfo) }
        if newPlayerActive != playerActive {
            playerActive = newPlayerActive
            if playerActive {
                hideZoomOverlay()
            } else {
                syncZoomOverlay()
            }
        }
    }

    // MARK: 打开

    private func beginOpening() {
        guard phase == .waiting else { return }
        view.layoutIfNeeded()
        layoutForOpening()
        phase = .opening
        let page = currentPage

        if UIAccessibility.isReduceMotionEnabled {
            // 不位移，只渐显：照片已经在静止位置。
            fade(
                {
                    page.alpha = 1
                    self.backdrop.alpha = 1
                    self.chromeContainer.alpha = 1
                    self.playButton.alpha = 1
                },
                completion: { [weak self] position in
                    guard let self, position == .end, phase == .opening else { return }
                    becomeResting()
                })
            return
        }

        animate(
            ViewerTiming.open,
            {
                self.applyRestPoses()
                page.alpha = 1
                self.playButton.alpha = 1
            },
            completion: { [weak self] position in
                // 被手指或返回键打断时以 `.current` 收场，那时的后续由打断的那一方接手。
                guard let self, position == .end, phase == .opening else { return }
                becomeResting()
            })
        // 背景与控件另起一个更快的淡入，不跟着照片的弹簧走。
        fade {
            self.backdrop.alpha = 1
            self.chromeContainer.alpha = 1
        }
    }

    /// layoutForOpening 把舞台摆成飞行的起点：大图在网格那一格上（找不到格子就是自己缩小 60% 的位置并淡入），背景与控件全透明。
    /// 减弱动态效果时不做位移，大图直接在静止位置、透明，靠渐显出现。
    private func layoutForOpening() {
        applyRestPoses()
        backdrop.alpha = 0
        chromeContainer.alpha = 0
        playButton.alpha = 0
        let page = currentPage
        guard !UIAccessibility.isReduceMotionEnabled else {
            page.alpha = 0
            return
        }
        let item = items[index]
        let source = flightSourceRect(item)
        let fit = ViewerGeometry.fit(aspect: item.aspect, in: size)
        place(page, ViewerGeometry.flightAnchor(source: source, fit: fit))
        page.alpha = source == nil ? 0 : 1
        playButton.center = page.center
    }

    /// becomeResting 是所有动画收场后的静止态：这时才把飞行途中到的大图换上去，换图不改变任何一页的位置。
    private func becomeResting() {
        phase = .resting
        for page in pages.values {
            if let picture = page.pendingImage { page.show(picture) }
        }
        syncZoomOverlay()
    }

    // MARK: 关闭

    /// close 把大图收回网格里它的那一格，背景与控件同时淡去；收完之后才通知外面撤掉覆盖层。
    /// 从拖拽松手进来时带上手指的竖向速度，由 `ViewerGeometry.releaseVelocity` 换算成弹簧初速度接上。
    /// 打开途中或回弹途中收起也行：先停在当前帧，再从那里飞。
    func close(dragVelocity: CGFloat = 0) {
        guard phase != .waiting, phase != .closing else { return }
        hideZoomOverlay()
        freezeAnimations()
        axis = nil
        dragBase = nil
        phase = .closing
        showsInfo = false
        events.willClose()
        chromeContainer.isUserInteractionEnabled = false

        let page = currentPage
        let item = items[index]
        let source = flightSourceRect(item)
        let target = ViewerGeometry.flightAnchor(
            source: source, fit: ViewerGeometry.fit(aspect: item.aspect, in: size))
        let finish: (UIViewAnimatingPosition) -> Void = { [weak self] position in
            guard position == .end else { return }
            self?.events.didClose()
        }

        // 邻页只在翻页途中收起时才会露在屏幕上，跟着一起淡掉。
        let neighbours = pages.values.filter { $0 !== page }
        if UIAccessibility.isReduceMotionEnabled {
            fade(
                {
                    page.alpha = 0
                    for neighbour in neighbours { neighbour.alpha = 0 }
                    self.backdrop.alpha = 0
                    self.chromeContainer.alpha = 0
                    self.playButton.alpha = 0
                }, completion: finish)
            return
        }

        let velocity =
            dragVelocity == 0
            ? 0 : ViewerGeometry.releaseVelocity(fingerVelocity: dragVelocity, from: page.center.y, to: target.midY)
        animate(
            ViewerTiming.close, velocity: velocity,
            {
                self.place(page, target)
                self.playButton.center = CGPoint(x: target.midX, y: target.midY)
                self.playButton.alpha = 0
                if source == nil { page.alpha = 0 }
            }, completion: finish)
        fade {
            for neighbour in neighbours { neighbour.alpha = 0 }
            self.backdrop.alpha = 0
            self.chromeContainer.alpha = 0
        }
    }

    // MARK: 翻页

    /// go 直接换到第几张：`animated` 时相邻的一张整排滑过去，隔得远的原地交叉淡入淡出（滑过去只会一闪而过）；
    /// 缩略图条被拖动时不带动画，页面跟着瞬间切换。减弱动态效果时一律不位移。
    func go(to position: Int, animated: Bool) {
        guard items.indices.contains(position), position != index, phase == .resting || phase == .settling else {
            return
        }
        hideZoomOverlay()
        freezeAnimations()
        // 上一次交叉淡入淡出被打断时，页可能停在半透明，这里统一恢复。
        for page in pages.values { page.alpha = 1 }
        let previous = index
        let animates = animated && !UIAccessibility.isReduceMotionEnabled
        guard animates else {
            setIndex(position)
            applyRestPoses()
            becomeResting()
            return
        }
        phase = .settling
        if abs(position - previous) == 1 {
            setIndex(position)
            animate(
                ViewerTiming.jump, { self.applyRestPoses() },
                completion: { [weak self] finished in
                    guard let self, finished == .end, phase == .settling else { return }
                    becomeResting()
                })
            return
        }
        // 先把旧的当前页从窗口里摘出来再换页，免得 `setIndex` 把它直接撤掉；它留在原地淡出。
        let outgoing = currentPage
        pages[previous] = nil
        outgoing.loadTask?.cancel()
        setIndex(position)
        applyRestPoses()
        let incoming = currentPage
        incoming.alpha = 0
        fade(
            {
                incoming.alpha = 1
                outgoing.alpha = 0
            },
            completion: { [weak self] _ in
                outgoing.removeFromSuperview()
                guard let self, phase == .settling else { return }
                becomeResting()
            })
    }

    /// setIndex 换当前页：窗口里补上新进来的邻页、撤掉出去的，并把新序号报给外面。
    private func setIndex(_ position: Int) {
        guard position != index else { return }
        index = position
        playButton.isHidden = !items[position].kind.isVideo
        ensurePages()
        refreshAccessibility()
        events.indexChanged(position)
    }

    // MARK: 页面窗口

    /// ensurePages 让场上只有当前页与前后各一张：新进来的页摆在它的静止位置（在屏幕外），出去的页直接撤掉，其余视图不动。
    private func ensurePages() {
        let window = ViewerGeometry.pageWindow(around: index, count: items.count)
        for (position, page) in pages where !window.contains(position) {
            page.loadTask?.cancel()
            page.removeFromSuperview()
            pages[position] = nil
        }
        for position in window where pages[position] == nil {
            addPage(position)
        }
    }

    private func addPage(_ position: Int) {
        let item = items[position]
        let page = PhotoPageView(item: item, position: position)
        if let cached = images?.bestCached(item) { page.show(cached) }
        page.accessibilityLabel = label(item)
        page.onAdjust = { [weak self] step in
            guard let self else { return }
            go(to: index + step, animated: true)
        }
        view.insertSubview(page, belowSubview: zoomScroll)
        pages[position] = page
        place(page, restRect(position))
        let images = images
        page.loadTask = Task { [weak self, weak page] in
            guard let picture = await images?.full(item) else { return }
            guard let self, let page else { return }
            deliver(picture, to: page)
        }
    }

    /// deliver 把画好的大图交给页：飞行途中先存着、飞完再换，其余时候直接换；缩放层正盖着这一页时一起换。
    private func deliver(_ picture: UIImage, to page: PhotoPageView) {
        if phase == .opening || phase == .closing {
            page.pendingImage = picture
        } else {
            page.show(picture)
            if page === pages[index], !zoomScroll.isHidden { zoomContent.image = page.picture }
        }
    }

    /// refreshAccessibility 让读屏与界面测试只看到当前这一页，邻页藏起来；各页的标识符照旧区分。
    private func refreshAccessibility() {
        for (position, page) in pages {
            let isCurrent = position == index
            page.accessibilityElementsHidden = !isCurrent
            page.accessibilityIdentifier = isCurrent ? "places.viewer.photo" : "places.viewer.photo.\(position)"
            page.accessibilityTraits = isCurrent ? [.image, .adjustable] : [.image]
        }
    }

    // MARK: 姿态

    private func restRect(_ position: Int) -> CGRect {
        ViewerGeometry.restRect(
            aspect: items[position].aspect, in: size, offset: position - index, lifted: showsInfo)
    }

    /// place 把一页摆到某个矩形：只设 `bounds` 与 `center`，不用 transform，飞行时图才会随框的长宽比从裁切过渡到完整。
    private func place(_ page: PhotoPageView, _ rect: CGRect) {
        page.bounds = CGRect(origin: .zero, size: rect.size)
        page.center = CGPoint(x: rect.midX, y: rect.midY)
    }

    /// applyRestPoses 把所有页摆回静止位置；放在动画块里调用就是「飞回去」。
    private func applyRestPoses() {
        guard size.width > 0 else { return }
        for (position, page) in pages { place(page, restRect(position)) }
        playButton.center = currentPage.center
        let scale = showsInfo ? ViewerGeometry.liftScale : 1
        playButton.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    /// flightSourceRect 是某一张在网格里的屏幕位置，换算到舞台的坐标里；它不在屏幕上就是 nil。
    private func flightSourceRect(_ item: MediaItem) -> CGRect? {
        guard let frame = sourceFrame(item.id) else { return nil }
        return ViewerGeometry.flightSource(view.convert(frame, from: nil), in: size)
    }

    // MARK: 控件、信息卡片与播放

    private func setChromeHidden(_ hidden: Bool) {
        hidesChrome = hidden
        let chrome: UIView = chromeContainer
        if hidden {
            UIView.animate(springDuration: ViewerTiming.jump.duration, bounce: 0) {
                self.scrim.alpha = 1
                chrome.alpha = 0
            } completion: { [weak self] _ in
                // 淡完之后直接把控件藏起来：读屏与界面测试都不会再碰到看不见的按钮。
                guard let self, hidesChrome else { return }
                chrome.isHidden = true
            }
        } else {
            chrome.isHidden = false
            chrome.alpha = 0
            UIView.animate(springDuration: ViewerTiming.jump.duration, bounce: 0) {
                self.scrim.alpha = 0
                chrome.alpha = 1
            }
        }
    }

    /// setShowsInfo 让当前页随信息卡片上抬缩小或落回；手指还在拖时等松手统一落位。
    private func setShowsInfo(_ value: Bool) {
        hideZoomOverlay()
        showsInfo = value
        guard phase == .resting || phase == .settling else { return }
        freezeAnimations()
        guard !UIAccessibility.isReduceMotionEnabled else {
            applyRestPoses()
            becomeResting()
            return
        }
        phase = .settling
        animate(
            ViewerTiming.lift, { self.applyRestPoses() },
            completion: { [weak self] position in
                guard let self, position == .end, phase == .settling else { return }
                becomeResting()
            })
    }

    private func play() {
        guard phase == .resting, items[index].kind.isVideo else { return }
        hideZoomOverlay()
        events.play(items[index])
    }

    // MARK: 手势

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard phase != .waiting, phase != .closing else { return false }
        if gestureRecognizer === panRecognizer {
            return !zoomScroll.isTransformed
        }
        return true
    }

    /// 落在控件层或播放键上的触摸归它们自己（按钮、缩略图条的拖动），舞台的单击与拖动都不要。
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let touched = touch.view else { return true }
        return !touched.isDescendant(of: chromeContainer) && !touched.isDescendant(of: playButton)
    }

    @objc private func handleTap() {
        guard phase == .resting, !zoomScroll.isPinching else { return }
        events.toggleChrome()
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

    /// beginDrag 在手指落下时记住当前的样子；有动画在跑（打开、回弹、翻页）就先把它们停在当前帧，从那里接手。
    private func beginDrag() {
        hideZoomOverlay()
        freezeAnimations()
        // 被打断的打开、交叉淡入淡出可能停在半透明：用户既然伸手去拖，就当作已经打开，大图与播放键都恢复不透明。
        for page in pages.values { page.alpha = 1 }
        playButton.alpha = 1
        phase = .dragging
        axis = nil
        dragBase = DragBase(
            frames: pages.mapValues(\.frame), backdropAlpha: backdrop.alpha, chromeAlpha: chromeContainer.alpha,
            playScale: playButton.transform.a)
    }

    private func updateDrag(_ point: CGPoint) {
        guard phase == .dragging, let base = dragBase else { return }
        let translation = CGSize(width: point.x, height: point.y)
        if axis == nil { axis = ViewerGeometry.lockedAxis(for: translation) }
        switch axis {
        case .vertical:
            guard let baseRect = base.frames[index] else { return }
            let pose = ViewerGeometry.dragPose(from: baseRect, translation: translation)
            let page = currentPage
            place(page, pose.rect)
            backdrop.alpha = base.backdropAlpha * pose.backdropAlpha
            chromeContainer.alpha = base.chromeAlpha * pose.chromeAlpha
            let scale = base.playScale * pose.rect.width / baseRect.width
            playButton.center = page.center
            playButton.transform = CGAffineTransform(scaleX: scale, y: scale)
        case .horizontal:
            let shift = ViewerGeometry.pagerShift(
                for: translation.width, atFirst: index == 0, atLast: index == items.count - 1)
            for (position, page) in pages {
                guard let frame = base.frames[position] else { continue }
                place(page, frame.offsetBy(dx: shift, dy: 0))
            }
            playButton.center = currentPage.center
        case nil:
            break
        }
    }

    private func endDrag(_ point: CGPoint, velocity: CGPoint) {
        guard phase == .dragging else { return }
        let locked = axis
        axis = nil
        dragBase = nil
        switch locked {
        case .vertical: finishVertical(translation: point.y, velocity: velocity.y)
        case .horizontal: finishHorizontal(translation: point.x, velocity: velocity.x)
        case nil: settle(ViewerTiming.snapBack)
        }
    }

    private func finishVertical(translation: CGFloat, velocity: CGFloat) {
        switch ViewerGeometry.verticalOutcome(translation: translation, velocity: velocity) {
        case .close:
            close(dragVelocity: velocity)
        case .showInfo:
            // 先记下再通知：外面把卡片弹出来、回头再同步状态时，已经是一致的，不会再动一次。
            showsInfo = true
            events.showInfo()
            settle(ViewerTiming.lift)
        case .snapBack:
            settle(ViewerTiming.snapBack)
        }
    }

    private func finishHorizontal(translation: CGFloat, velocity: CGFloat) {
        let outcome = ViewerGeometry.horizontalOutcome(
            translation: translation, velocity: velocity, width: size.width, hasPrevious: index > 0,
            hasNext: index < items.count - 1)
        let target =
            switch outcome {
            case .next: index + 1
            case .previous: index - 1
            case .stay: index
            }
        // 整排页面是刚性地一起走，目标页还差多远，所有页就差多远，一个归一化速度够用。
        let from = pages[target]?.center.x ?? 0
        setIndex(target)
        let initialVelocity = ViewerGeometry.releaseVelocity(
            fingerVelocity: velocity, from: from, to: restRect(target).midX)
        settle(ViewerTiming.paging, velocity: initialVelocity)
    }

    /// settle 松手后把所有页落回静止位置，背景与控件同时淡回来；减弱动态效果时直接到位。
    private func settle(_ spring: ViewerTiming.Spring, velocity: Double = 0) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            applyRestPoses()
            backdrop.alpha = 1
            chromeContainer.alpha = 1
            becomeResting()
            return
        }
        phase = .settling
        animate(
            spring, velocity: velocity, { self.applyRestPoses() },
            completion: { [weak self] position in
                guard let self, position == .end, phase == .settling else { return }
                becomeResting()
            })
        fade {
            self.backdrop.alpha = 1
            self.chromeContainer.alpha = 1
        }
    }

    // MARK: 动画

    /// animate 用弹簧推动一组属性；`velocity` 是归一化初速度（1 表示每秒走完全程）。
    /// 一个标量同时给位置与大小用，与整段飞行共用一条时间曲线。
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

    /// fade 是背景与控件的快速淡入淡出，不跟照片的弹簧共用时长。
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

    /// freezeAnimations 把正在跑的动画停在当前帧，并把当前帧的值写回视图：之后读到的位置就是眼前看到的位置。
    /// 被停下的动画以 `.current` 收场，各处的收尾只认 `.end`。
    private func freezeAnimations() {
        let running = animators
        animators.removeAll()
        for animator in running where animator.state == .active {
            animator.stopAnimation(false)
            animator.finishAnimation(at: .current)
        }
    }

    // MARK: 缩放

    /// syncZoomOverlay 只在静止态把当前页的大图交给全屏的缩放滚动视图：缩放层铺满屏幕，
    /// 所以放大到超过原来那张图所在的一条时，画面可以向屏幕四周展开，而不是只在那一条里裁剪。
    private func syncZoomOverlay() {
        guard phase == .resting, !showsInfo, !playerActive, size.width > 0, size.height > 0 else {
            hideZoomOverlay()
            return
        }
        let page = currentPage
        if let hidden = hiddenForZoom, hidden !== page { hidden.hidesPicture = false }
        hiddenForZoom = nil
        page.alpha = 1
        page.hidesPicture = false
        zoomContent.image = page.picture
        zoomScroll.frame = view.bounds
        zoomScroll.isHidden = false
        zoomScroll.prepare(restSize: page.bounds.size)
    }

    /// hideZoomOverlay 收起缩放层并回到 1 倍；被它盖住的那一页恢复显示。
    private func hideZoomOverlay() {
        zoomScroll.resetZoom()
        zoomScroll.isHidden = true
        if let page = hiddenForZoom {
            page.hidesPicture = false
            hiddenForZoom = nil
        }
    }

    /// zoomTransformedChanged 在捏合或放大时藏起底下那一页的图（不然放大后还会露出没放大的那一张），缩回 1 倍再显示；
    /// 只清图不藏视图，这一页仍是读屏与界面测试里的那个元素，位置也还是原来那张图的矩形。
    private func zoomTransformedChanged(_ transformed: Bool) {
        guard phase == .resting, !zoomScroll.isHidden, !playerActive, !showsInfo else { return }
        let page = currentPage
        if transformed {
            hiddenForZoom = page
            page.hidesPicture = true
        } else if let hidden = hiddenForZoom {
            if hidden === page { hidden.hidesPicture = false }
            hiddenForZoom = nil
        }
    }
}
