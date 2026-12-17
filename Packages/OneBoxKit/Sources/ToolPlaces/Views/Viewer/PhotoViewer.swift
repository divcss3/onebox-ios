import OneBoxDesign
import SwiftUI

/// PhotoViewer 是照片与视频的详情页，以全屏覆盖的形式盖在网格页上。
///
/// - 常规态：浅色底，顶部悬浮栏（返回键与两行胶囊标题）、居中的大图、底部缩略图条与一个爱心按钮。
/// - 沉浸态：单击大图，所有控件淡出、背景变成纯黑，再单击恢复。
/// - 手势（方向锁定，一次拖动只认一个方向）：往上滑弹出 EXIF 卡片；往下滑大图跟手缩小、松手后飞回网格里的那一格；左右滑换上一张、下一张。
///
/// 大图的出现、关闭与手势都在 UIKit 舞台里（`PhotoTransitionController`），所以覆盖层本身是不带系统动画地盖上去的（见 `PlaceGridPage.open`）。
/// 这一层只管 SwiftUI 的事：控件层的内容、EXIF 卡片、状态栏、触觉与读屏的「返回」手势。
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
        PhotoTransitionView(
            items: items, startIndex: index, sourceFrame: sourceFrame,
            label: { PlacesCopy.cellLabel(item: $0, time: model.timeLabel(of: $0)) }, events: events, handle: handle,
            regions: regions,
            chrome: AnyView(chrome(insets: safeInsets).environment(model).environment(\.chromeRegions, regions)),
            showsInfo: showsInfo, hidesChrome: hidesChrome
        )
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
        .onChange(of: index) { _, position in
            onIndexChange(items[position].id)
        }
        .haptic(.selection, trigger: index)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { handle.close() }
        .accessibilityIdentifier("places.viewer")
    }

    /// events 是舞台报来的事。它们只改这里的状态与调外面给的回调，不依赖某一次 `body` 的值，舞台创建时拿到一份就够。
    private var events: PhotoTransitionController.Events {
        PhotoTransitionController.Events(
            indexChanged: { index = $0 },
            toggleChrome: { hidesChrome.toggle() },
            showInfo: { showsInfo = true },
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
        return VStack(spacing: 0) {
            ViewerTopBar(
                title: title, time: model.timeLabel(of: item), onBack: { handle.close() },
                onInfo: {
                    guard !closing else { return }
                    showsInfo = true
                }
            )
            .padding(.top, insets.top + Spacing.xs)
            Spacer(minLength: 0)
            VStack(spacing: Spacing.md) {
                ViewerScrubber(items: items, index: index) { position, animated in
                    handle.go(to: position, animated: animated)
                }
                .chromeRegion("scrubber")
                ViewerFavoriteButton(isFavorite: model.isFavorite(item.id)) { model.toggleFavorite(item.id) }
                    .chromeRegion("favorite")
            }
            .padding(.bottom, max(insets.bottom, Spacing.lg))
        }
    }
}
