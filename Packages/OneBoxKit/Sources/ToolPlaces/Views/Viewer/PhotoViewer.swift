import OneBoxDesign
import SwiftUI

/// PhotoViewer 是照片与视频的详情页，以全屏覆盖的形式盖在网格页上。
///
/// - 常规态：浅色底，顶部悬浮栏（返回键与两行胶囊标题）、居中的大图、底部缩略图条与一个爱心按钮。
/// - 沉浸态：单击大图，所有控件淡出、背景变成纯黑，再单击恢复。
/// - 手势（方向锁定，一次拖动只认一个方向）：往上滑弹出 EXIF 卡片；往下滑大图跟手缩小、松手后飞回网格里的那一格；左右滑换上一张、下一张。
///
/// 出现与关闭的动画、手势都是自己画的，所以覆盖层本身是不带系统动画地盖上去的（见 `PlaceGridPage.open`）。
struct PhotoViewer: View {
    let items: [MediaItem]
    /// sourceFrame 回答一个条目在网格里的屏幕位置；不在屏幕上时返回 nil，大图就从中心缩小淡出。
    let sourceFrame: (String) -> CGRect?
    /// onIndexChange 在换了一张时回报它的编号，网格借此滚到那一格，关闭时大图才有地方可飞。
    let onIndexChange: (String) -> Void
    let onClose: () -> Void

    @Environment(PlacesModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var index: Int
    /// progress 是出现与关闭的进度：0 是缩略图在网格里的位置与大小，1 是铺满屏幕。
    @State private var progress: CGFloat = 0
    /// backdropAlpha 与 chromeAlpha 是背景与控件的透明度：拖拽时跟手变化，出现与关闭时用更快的淡入淡出，
    /// 不跟照片的弹簧共用同一个时长。
    @State private var backdropAlpha: Double = 0
    @State private var chromeAlpha: Double = 0
    /// photoAlpha 只在「减弱动态效果」下让照片渐隐，那时不做位移。
    @State private var photoAlpha: Double = 1
    @State private var hidesChrome = false
    /// pagerShift 是横向拖动时整排页面的位移。
    @State private var pagerShift: CGFloat = 0
    /// drag 是竖向拖动时大图跟手的位移：向下是关闭，向上是弹出信息。
    @State private var drag: CGSize = .zero
    @State private var axis: Axis?
    @State private var showsInfo = false
    @State private var sheetHeight: CGFloat = 280
    @State private var closing = false
    @State private var playing = false
    /// safeInsets 是屏幕真实的安全区：整个详情页铺满屏幕、忽略了安全区，顶栏与底栏要自己躲开刘海与主屏幕指示条。
    @State private var safeInsets = EdgeInsets()

    /// pageGap 是相邻两页之间的空隙，翻页时两张照片不会贴在一起。
    private let pageGap: CGFloat = 20

    init(
        items: [MediaItem], startIndex: Int, sourceFrame: @escaping (String) -> CGRect?,
        onIndexChange: @escaping (String) -> Void, onClose: @escaping () -> Void
    ) {
        self.items = items
        self.sourceFrame = sourceFrame
        self.onIndexChange = onIndexChange
        self.onClose = onClose
        _index = State(initialValue: startIndex)
    }

    private var current: MediaItem { items[index] }

    /// dismissFraction 是向下拖了多少（0…1）：照片随之缩小。
    private var dismissFraction: CGFloat { ViewerGeometry.dismissFraction(for: drag.height) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                background
                pager(size: size)
                // 沉浸态直接把控件从视图树里拿掉（而不是只让它们透明）：读屏与界面测试都不会再碰到看不见的按钮。
                if !hidesChrome {
                    chrome(insets: safeInsets).transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
            .animation(.smooth(duration: 0.28), value: hidesChrome)
        }
        .ignoresSafeArea()
        // 读安全区的探针放在 `ignoresSafeArea` 之外：在它里面读到的永远是 0。
        .overlay {
            Color.clear
                .onGeometryChange(for: EdgeInsets.self) {
                    $0.safeAreaInsets
                } action: {
                    safeInsets = $0
                }
                .allowsHitTesting(false)
        }
        .statusBarHidden(hidesChrome)
        .sheet(isPresented: $showsInfo) {
            ExifSheet(exif: current.exif, height: $sheetHeight)
        }
        .onAppear {
            if reduceMotion {
                progress = 1
                photoAlpha = 0
                withAnimation(ViewerTiming.fade) {
                    photoAlpha = 1
                    backdropAlpha = 1
                    chromeAlpha = 1
                }
            } else {
                withAnimation(ViewerTiming.open) { progress = 1 }
                withAnimation(ViewerTiming.fade) {
                    backdropAlpha = 1
                    chromeAlpha = 1
                }
            }
        }
        .onChange(of: index) { _, position in
            playing = false
            onIndexChange(items[position].id)
        }
        .haptic(.selection, trigger: index)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { close() }
        .accessibilityIdentifier("places.viewer")
    }

    // MARK: 背景

    /// background 常规态是系统的浅灰（深色下是黑），沉浸态是纯黑；出现与关闭时由 backdropAlpha 快速淡入淡出，
    /// 往下拖时跟手变淡，透出后面的网格。
    private var background: some View {
        ZStack {
            Token.canvas
            Token.scrim.opacity(hidesChrome ? 1 : 0)
        }
        .opacity(backdropAlpha)
        .animation(.smooth(duration: 0.3), value: hidesChrome)
        .ignoresSafeArea()
    }

    // MARK: 页面

    private func pager(size: CGSize) -> some View {
        ZStack {
            ForEach(items.indices.filter { abs($0 - index) <= 1 }, id: \.self) { position in
                page(position, size: size)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(dragGesture(size: size))
        .onTapGesture { toggleChrome() }
        .animation(.spring(duration: 0.34, bounce: 0.1), value: showsInfo)
    }

    private func page(_ position: Int, size: CGSize) -> some View {
        let item = items[position]
        let isCurrent = position == index
        let fit = ViewerGeometry.fit(aspect: item.scene.aspect, in: size)
        let source = sourceFrame(item.id)
        let rect = isCurrent ? ViewerGeometry.interpolate(source ?? fit.scaled(0.6), fit, progress) : fit
        let infoLift: CGFloat = showsInfo ? -size.height * 0.1 : 0
        let scale = isCurrent ? (1 - 0.3 * dismissFraction) * (showsInfo ? 0.86 : 1) : 1
        let upward = drag.height < 0 ? drag.height * 0.35 : drag.height
        return MockPhotoView(item, quality: .full)
            .frame(width: rect.width, height: rect.height)
            .overlay { if isCurrent && item.kind.isVideo { playControl(item).opacity(photoAlpha * Double(progress)) } }
            .scaleEffect(scale)
            .opacity(isCurrent ? photoAlpha * (source == nil ? Double(progress) : 1) : 1)
            .position(
                x: rect.midX + CGFloat(position - index) * (size.width + pageGap) + pagerShift
                    + (isCurrent ? drag.width : 0),
                y: rect.midY + (isCurrent ? upward + infoLift : 0)
            )
            .accessibilityElement()
            .accessibilityLabel(PlacesCopy.cellLabel(item: item, time: model.timeLabel(of: item)))
            .accessibilityAddTraits(.isImage)
            .accessibilityHidden(!isCurrent)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: go(to: index + 1, animated: true)
                case .decrement: go(to: index - 1, animated: true)
                @unknown default: break
                }
            }
            .accessibilityIdentifier(isCurrent ? "places.viewer.photo" : "places.viewer.photo.\(position)")
    }

    /// playControl 是视频封面正中的播放键：点一下在播放与暂停之间切换（模拟数据里没有真正的视频，只切换图标）。
    private func playControl(_ item: MediaItem) -> some View {
        Button {
            playing.toggle()
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.title)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.floating)
        .scaleEffect(1.25)
        .accessibilityLabel(playing ? PlacesCopy.pause : PlacesCopy.play)
        .accessibilityIdentifier("places.viewer.play")
    }

    // MARK: 控件

    private func chrome(insets: EdgeInsets) -> some View {
        let item = current
        let title = model.place(of: item)?.title ?? ""
        return VStack(spacing: 0) {
            ViewerTopBar(title: title, time: model.timeLabel(of: item), onBack: { close() }, onInfo: { showInfo() })
                .padding(.top, insets.top + Spacing.xs)
            Spacer(minLength: 0)
            VStack(spacing: Spacing.md) {
                ViewerScrubber(items: items, index: index) { position, animated in go(to: position, animated: animated)
                }
                ViewerFavoriteButton(isFavorite: model.isFavorite(item.id)) { model.toggleFavorite(item.id) }
            }
            .padding(.bottom, max(insets.bottom, Spacing.lg))
        }
        .opacity(chromeAlpha)
        .allowsHitTesting(!closing)
    }

    // MARK: 手势

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !closing else { return }
                if axis == nil {
                    let t = value.translation
                    guard hypot(t.width, t.height) > 8 else { return }
                    axis = abs(t.width) > abs(t.height) ? .horizontal : .vertical
                }
                switch axis {
                case .horizontal:
                    var shift = value.translation.width
                    // 第一张再往右、最后一张再往左拖时有阻尼，手感上「到头了」。
                    if (index == 0 && shift > 0) || (index == items.count - 1 && shift < 0) { shift *= 0.35 }
                    pagerShift = shift
                case .vertical:
                    drag = value.translation
                    let fraction = ViewerGeometry.dismissFraction(for: value.translation.height)
                    backdropAlpha = Double(1 - fraction)
                    chromeAlpha = Double(1 - min(fraction * 5, 1))
                case nil:
                    break
                }
            }
            .onEnded { value in
                defer { axis = nil }
                switch axis {
                case .horizontal: finishPaging(value, size: size)
                case .vertical: finishVertical(value, size: size)
                case nil: break
                }
            }
    }

    private func finishPaging(_ value: DragGesture.Value, size: CGSize) {
        let shift = value.translation.width
        let projected = value.predictedEndTranslation.width
        let target: Int
        if (shift < -size.width * 0.25 || projected < -size.width * 0.5) && index < items.count - 1 {
            target = index + 1
        } else if (shift > size.width * 0.25 || projected > size.width * 0.5) && index > 0 {
            target = index - 1
        } else {
            target = index
        }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.1)) {
            index = target
            pagerShift = 0
        }
    }

    private func finishVertical(_ value: DragGesture.Value, size: CGSize) {
        let moved = value.translation.height
        let projected = value.predictedEndTranslation.height
        if moved > 0 && (moved > 130 || projected > 360) {
            close(dragVelocity: value.velocity.height, in: size)
        } else if moved < 0 && (moved < -60 || projected < -240) {
            showInfo()
            withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) { drag = .zero }
        } else {
            withAnimation(reduceMotion ? nil : ViewerTiming.snapBack) { drag = .zero }
            withAnimation(reduceMotion ? nil : ViewerTiming.fade) {
                backdropAlpha = 1
                chromeAlpha = 1
            }
        }
    }

    // MARK: 动作

    private func toggleChrome() {
        guard !closing else { return }
        hidesChrome.toggle()
    }

    private func showInfo() {
        guard !closing else { return }
        showsInfo = true
    }

    /// go 换到第几张：`animated` 时整排页面滑过去；缩略图条被拖动时直接换，页面跟着瞬间切换。
    private func go(to position: Int, animated: Bool) {
        guard items.indices.contains(position), position != index else { return }
        if animated && !reduceMotion {
            withAnimation(.smooth(duration: 0.3)) { index = position }
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { index = position }
        }
    }

    /// close 把大图收回网格里它的那一格，同时背景与控件淡去；收完之后才真正撤掉覆盖层。
    /// 从拖拽松手进来时带上手指的竖向速度，由 `ViewerGeometry.releaseVelocity` 换算成弹簧初速度接上。
    private func close(dragVelocity: CGFloat = 0, in size: CGSize? = nil) {
        guard !closing else { return }
        closing = true
        showsInfo = false
        guard !reduceMotion else {
            withAnimation(ViewerTiming.fade) {
                photoAlpha = 0
                backdropAlpha = 0
                chromeAlpha = 0
            } completion: {
                onClose()
            }
            return
        }
        var initialVelocity = 0.0
        if let size, drag != .zero {
            let fit = ViewerGeometry.fit(aspect: current.scene.aspect, in: size)
            let target = sourceFrame(current.id)?.midY ?? fit.midY
            let currentY = fit.midY + drag.height
            initialVelocity = ViewerGeometry.releaseVelocity(fingerVelocity: dragVelocity, from: currentY, to: target)
        }
        withAnimation(ViewerTiming.close(initialVelocity: initialVelocity)) {
            progress = 0
            drag = .zero
            pagerShift = 0
        } completion: {
            onClose()
        }
        withAnimation(ViewerTiming.fade) {
            backdropAlpha = 0
            chromeAlpha = 0
        }
    }
}

/// ViewerTiming 是详情页出现、关闭与松手的节奏，按系统「照片」的录屏逐帧对齐：
/// `spring(duration:)` 的 duration 比观感上的总时长略短，0.26 与 0.24 对出来的打开与收起曲线和系统最接近；
/// 都是不过冲的临界阻尼弹簧，背景与控件 0.18 秒就淡完，焦点留在照片上。
private enum ViewerTiming {
    static let open = Animation.spring(duration: 0.26, bounce: 0)
    static let fade = Animation.easeOut(duration: 0.18)
    static let snapBack = Animation.spring(duration: 0.28, bounce: 0)

    /// close 收起照片的弹簧；initialVelocity 是归一化初速度（朝目标为正）。
    static func close(initialVelocity: Double) -> Animation {
        .interpolatingSpring(duration: 0.24, bounce: 0, initialVelocity: initialVelocity)
    }
}

/// ViewerGeometry 是详情页里与布局有关的几个纯算术。
enum ViewerGeometry {
    /// fit 是长宽比为 `aspect` 的图在 `size` 里完整放下、居中的矩形。
    static func fit(aspect: Double, in size: CGSize) -> CGRect {
        let boxAspect = size.width / size.height
        let width = aspect > boxAspect ? size.width : size.height * aspect
        let height = aspect > boxAspect ? size.width / aspect : size.height
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    /// interpolate 在两个矩形之间按 `t`（0 是 `from`、1 是 `to`）线性插值。
    static func interpolate(_ from: CGRect, _ to: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(
            x: from.minX + (to.minX - from.minX) * t, y: from.minY + (to.minY - from.minY) * t,
            width: from.width + (to.width - from.width) * t, height: from.height + (to.height - from.height) * t)
    }

    /// dismissFraction 是往下拖了多远（0…1），拖满 320 pt 到 1。
    static func dismissFraction(for height: CGFloat) -> CGFloat {
        max(0, min(height / 320, 1))
    }

    /// releaseVelocity 把松手时的竖向速度（点/秒）按剩余距离换算成弹簧的归一化初速度：
    /// 正值朝目标、负值继续远离目标；目标与当前位置太近时返回 0，特别快的甩动封顶，免得飞出屏幕。
    static func releaseVelocity(fingerVelocity: CGFloat, from: CGFloat, to: CGFloat) -> Double {
        let remaining = to - from
        guard abs(remaining) > 1 else { return 0 }
        return Double(max(-6, min(6, fingerVelocity / remaining)))
    }
}

extension CGRect {
    /// scaled 以中心为不动点把矩形缩放 `factor` 倍。
    func scaled(_ factor: CGFloat) -> CGRect {
        CGRect(
            x: midX - width * factor / 2, y: midY - height * factor / 2, width: width * factor, height: height * factor)
    }
}
