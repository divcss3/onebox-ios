import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PlacesOverrides 是「地点」里能被测试环境换掉的几样东西：夹具模式用写死的位置与「现在」、收藏不写进真机的 UserDefaults、
/// 样例视频不自动播。真机上一律是默认值（系统定位、真实时间、收藏落在 UserDefaults、自动播放），
/// 由夹具安装器（Debug 里才有）设置。
public struct PlacesOverrides: Sendable {
    /// locator 为 nil 时用系统定位。
    public var locator: PlacesLocator?
    /// now 是详情页「今天、昨天」算的那个现在；nil 是真实的现在。
    public var now: Date?
    /// keepsFavoritesInMemory 为真时收藏只记在内存里：界面测试每次都从空白开始。
    public var keepsFavoritesInMemory: Bool
    /// autoplaysVideo 为假时视频读到长度之后停在起点，等用户点播放：样例视频只有几秒，自动播会让截图停在不确定的一帧。
    public var autoplaysVideo: Bool

    public init(
        locator: PlacesLocator? = nil, now: Date? = nil, keepsFavoritesInMemory: Bool = false,
        autoplaysVideo: Bool = true
    ) {
        self.locator = locator
        self.now = now
        self.keepsFavoritesInMemory = keepsFavoritesInMemory
        self.autoplaysVideo = autoplaysVideo
    }
}

extension EnvironmentValues {
    @Entry public var placesOverrides = PlacesOverrides()
}

/// PlacesRootView 是「地点」的根视图：仿 Apple 相册「地点」的地图相册，浏览服务器上的影像库（照片与视频，`/api/places/*`）。
/// 它只在 iOS 上有（Web 没有对应页面，见 `docs/ios.md` 的「已知差异」），仅超级管理员，从「更多」进入，进入之后不显示底部标签栏。
public struct PlacesRootView: View {
    @Environment(\.toolContext) private var context
    @Environment(\.placesOverrides) private var overrides

    public init() {}

    public var body: some View {
        Group {
            if let context {
                PlacesPage(context: context, overrides: overrides)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.places.root")
    }
}

/// PlacesPage 持有这一页的状态：影像库、定位器。模型只造一次；读取与轮询只在这一页看得见时进行（`onToolRunning`）。
private struct PlacesPage: View {
    @State private var model: PlacesModel
    private let locator: PlacesLocator

    init(context: ToolContext, overrides: PlacesOverrides) {
        let now = overrides.now
        _model = State(
            initialValue: PlacesModel(
                api: LivePlacesAPI(client: context.api),
                images: PlacesImages(api: context.api, cache: context.images),
                owner: context.identity.email,
                favorites: overrides.keepsFavoritesInMemory ? MemoryFavoritesStore() : UserDefaultsFavoritesStore(),
                now: { now ?? .now },
                toasts: context.toasts,
                autoplaysVideo: overrides.autoplaysVideo))
        locator = overrides.locator ?? .system()
    }

    var body: some View {
        PlacesMapPage(locator: locator)
            .environment(model)
            .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }
}
