import OneBoxDesign
import SwiftUI

/// PhotoViewer 是照片与视频的详情页，以全屏覆盖的形式盖在网格页上。
///
/// - 常规态：浅色底，顶部悬浮栏（返回键、两行胶囊标题与爱心）、居中的大图、底部缩略图条。
/// - 沉浸态：单击大图，所有控件淡出、背景变成纯黑，再单击恢复。
/// - 手势（方向锁定，一次拖动只认一个方向）：往上滑弹出 EXIF 卡片；往下滑大图跟手缩小、松手后飞回网格里的那一格；左右滑换上一张、下一张。
/// - 视频：封面正中是播放键，点它盖上全屏播放器（`PlacesVideoPlayer`）；搜索命中了视频里的某几段时，缩略图条上方多一条蓝色的命中进度条。
///
/// 大图的出现、关闭与手势都在 UIKit 舞台里（`PhotoTransitionController`），所以覆盖层本身是不带系统动画地盖上去的（见 `PlaceGridPage.open`）。
/// 这一层只管 SwiftUI 的事：控件层的内容、EXIF 卡片、播放器、状态栏、触觉与读屏的「返回」手势。
struct PhotoViewer: View {
    let items: [MediaItem]
    /// sourceFrame 回答一个条目在网格里的屏幕位置；不在屏幕上时返回 nil，大图就从中心缩小淡出。
    let sourceFrame: (String) -> CGRect?
    /// onIndexChange 在换了一张时回报它的编号，网格借此滚到那一格，关闭时大图才有地方可飞。
    let onIndexChange: (String) -> Void
    let onClose: () -> Void

    @Environment(PlacesModel.self) private var model

    @State private var index: Int
    @State private var hidesChrome = false
    @State private var showsInfo = false
    @State private var sheetHeight: CGFloat = 280
    @State private var closing = false
    /// safeInsets 是屏幕真实的安全区：整个详情页铺满屏幕、忽略了安全区，顶栏与底栏要自己躲开刘海与主屏幕指示条。
    @State private var safeInsets = EdgeInsets()
    @State private var handle = ViewerStageHandle()
    @State private var regions = ChromeRegions()
    /// playing 是正在全屏播放的那个视频；nil 是没有在播。
    @State private var playing: MediaItem?
    /// hidesStageForPlayer 在播放器往下拖时藏起下面的详情舞台，好让覆盖层后面透出网格；
    /// 没到阈值弹回后恢复，松手关闭时详情页一起收起，不用再恢复。
    @State private var hidesStageForPlayer = false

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

    var body: some View {
        ZStack {
            stage
                // 播放器盖在上面时，下面的详情页不该再被读屏或界面测试当成可操作的内容。
                .accessibilityHidden(playing != nil)
            if let item = playing {
                PlacesVideoPlayer(
                    item: item, ranges: model.ranges(for: item), insets: safeInsets, sourceFrame: sourceFrame,
                    onClose: {
                        playing = nil
                        hidesStageForPlayer = false
                    },
                    onDismissToGrid: { onClose() },
                    onUnderlayHidden: { hidesStageForPlayer = $0 }
                )
                .transition(.opacity)
            }
        }
        .animated(Motion.standard(duration: 0.2), value: playing?.id)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { handle.close() }
        .accessibilityIdentifier("places.viewer")
    }

    /// stage 是详情页本体：UIKit 的舞台、读安全区的探针、EXIF 弹层。
    private var stage: some View {
        PhotoTransitionView(
            items: items, startIndex: index, images: model.images, sourceFrame: sourceFrame,
            label: { PlacesCopy.cellLabel(item: $0, time: model.timeLabel(of: $0)) }, events: events, handle: handle,
            regions: regions,
            chrome: AnyView(chrome(insets: safeInsets).environment(model).environment(\.chromeRegions, regions)),
            showsInfo: showsInfo, hidesChrome: hidesChrome, playerActive: playing != nil
        )
        .ignoresSafeArea()
        .opacity(hidesStageForPlayer ? 0 : 1)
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
        // 播放器是黑底，浅色外观下状态栏的字是黑的、会糊进黑底里，所以播放时和沉浸态一样把状态栏收起来。
        .statusBarHidden(hidesChrome || playing != nil)
        .sheet(isPresented: $showsInfo) {
            ExifSheet(item: current, height: $sheetHeight)
        }
        .onChange(of: index) { _, position in
            onIndexChange(items[position].id)
        }
        .haptic(.selection, trigger: index)
    }

    /// events 是舞台报来的事。它们只改这里的状态与调外面给的回调，不依赖某一次 `body` 的值，舞台创建时拿到一份就够。
    private var events: PhotoTransitionController.Events {
        PhotoTransitionController.Events(
            indexChanged: { index = $0 },
            toggleChrome: { hidesChrome.toggle() },
            showInfo: { showsInfo = true },
            play: {
                playing = $0
                hidesStageForPlayer = false
            },
            willClose: {
                closing = true
                showsInfo = false
            },
            didClose: { onClose() })
    }

    // MARK: 控件

    private func chrome(insets: EdgeInsets) -> some View {
        let item = current
        let title = model.place(of: item)?.title ?? ""
        let ranges = model.ranges(for: item)
        return VStack(spacing: 0) {
            ViewerTopBar(
                title: title, time: model.timeLabel(of: item), isFavorite: model.isFavorite(item.id),
                onBack: { handle.close() },
                onInfo: {
                    guard !closing else { return }
                    showsInfo = true
                },
                onFavorite: { model.toggleFavorite(item.id) }
            )
            .padding(.top, insets.top + Spacing.xs)
            Spacer(minLength: 0)
            if let seconds = item.kind.duration, !ranges.isEmpty {
                ViewerRangeStrip(duration: Double(seconds), ranges: ranges)
                    .padding(.horizontal, Spacing.xl)
                    .padding(.bottom, Spacing.md)
            }
            ViewerScrubber(items: items, index: index) { position, animated in
                handle.go(to: position, animated: animated)
            }
            .chromeRegion("scrubber")
            .padding(.bottom, max(insets.bottom, Spacing.lg))
        }
    }
}

/// ViewerRangeStrip 是视频封面下面的一条提示：进度条上与搜索相符的时间段涂成蓝色，旁边写出起止的时刻。
/// 只是看的，点播放键从第一段开始播；它不接触摸，点上去的触摸仍交给下面的舞台。
private struct ViewerRangeStrip: View {
    let duration: Double
    let ranges: [MatchRange]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            VideoRangeBar(duration: duration, ranges: ranges)
                .frame(height: 6)
            Text(PlacesCopy.rangesCaption(ranges))
                .font(Typography.caption.monospacedDigit())
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PlacesCopy.rangesLabel(ranges))
        .accessibilityIdentifier("places.viewer.ranges")
        .allowsHitTesting(false)
    }
}
