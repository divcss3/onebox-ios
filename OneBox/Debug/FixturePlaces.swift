#if DEBUG
    import Foundation
    import OneBoxShell
    import SwiftUI
    import ToolPlaces

    /// FixturePlaces 让夹具模式里的「地点」页每次都是同一个样子：位置写死、「现在」固定、收藏只放内存、样例视频不自动播放、
    /// 视频缓存每次启动换新目录。
    /// 真机的定位要系统弹窗授权，模拟器里的界面测试点不了它；时间若跟着真实的今天走，「今天」「昨天」的标签与月份条的范围每天都会变。
    /// 只在 Debug 里存在。
    enum FixturePlaces {
        /// 夹具里的「现在」是 2026-12-17 20:00（东八区）：库里最新的一张拍在同一天 15:58，其余的依次排到前一年。
        static let now = Date(timeIntervalSince1970: 1_797_508_800)

        /// 「我的位置」：夹具里三个地点的中间，蓝点不会被任何一个气泡盖住。
        static let here = PlacesCoordinate(latitude: 22.62, longitude: 114.10)

        /// install 给「地点」的根视图套上固定的覆盖项；别的应用原样返回。
        /// 场景 `places-locate-denied`、`places-locate-failed` 分别让定位被拒绝与失败，其余场景的定位都成功。
        static func install(on descriptor: ToolDescriptor, scenario: String?) -> ToolDescriptor {
            guard descriptor.meta.id == "places" else { return descriptor }
            let locator: PlacesLocator =
                switch scenario {
                case "places-locate-denied": .failing(.denied)
                case "places-locate-failed": .failing(.unavailable)
                default: .fixed(here)
                }
            let overrides = PlacesOverrides(
                locator: locator, now: now, keepsFavoritesInMemory: true, autoplaysVideo: false,
                videoCacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(
                    "places-video-fixture-\(UUID().uuidString)", isDirectory: true))
            let makeRoot = descriptor.makeRoot
            return ToolDescriptor(
                meta: descriptor.meta,
                makeRoot: { AnyView(makeRoot().environment(\.placesOverrides, overrides)) })
        }
    }
#endif
