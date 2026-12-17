import OneBoxCore
import OneBoxDesign
import UIKit

/// PlacesImages 是「地点」页取图的入口：缩略图与展示图都经 `RemoteImageCache` 带凭据取、缓存在内存里（地址里的 `v` 是修订号，换了文件就是新的一张）。
/// 同步取已经在内存里的（`cached*`），是为了详情页飞出去的第一帧就得是真图；异步取的（`thumb`、`full`）等网络。
@MainActor
struct PlacesImages {
    let api: APIClient
    let cache: RemoteImageCache

    func cachedThumb(_ item: MediaItem) -> UIImage? {
        cache.cached(at: item.thumbPath, query: item.revisionQuery)
    }

    /// cachedFull 是照片的展示图（2560 px 的 WebP）；视频的展示文件是 MP4，不是图，所以视频永远没有。
    func cachedFull(_ item: MediaItem) -> UIImage? {
        item.kind.isVideo ? nil : cache.cached(at: item.filePath, query: item.revisionQuery)
    }

    /// bestCached 是详情页此刻能立刻摆出来的最好的一张：展示图，没有就用缩略图。
    func bestCached(_ item: MediaItem) -> UIImage? {
        cachedFull(item) ?? cachedThumb(item)
    }

    func thumb(_ item: MediaItem) async -> UIImage? {
        await cache.image(at: item.thumbPath, query: item.revisionQuery, using: api)
    }

    /// full 是详情页的大图：照片取展示图；视频只有缩略图可当封面（播放时才下载整段视频，见 `PlacesModel.videoFile`）。
    func full(_ item: MediaItem) async -> UIImage? {
        guard !item.kind.isVideo else { return await thumb(item) }
        return await cache.image(at: item.filePath, query: item.revisionQuery, using: api)
    }

    /// prepare 在打开详情之前把这一张的展示图备好：大图常常已经在缓存里，那时立刻返回；等得久（超过 `grace`）就不再等，
    /// 详情页用缩略图起飞、大图到了再换，免得点下去没反应。下载本身不随等待结束而取消，之后详情页自己取图时会接上它。
    func prepare(_ item: MediaItem, grace: Duration = .milliseconds(250)) async {
        guard cachedFull(item) == nil, !item.kind.isVideo else { return }
        Task { _ = await full(item) }
        let deadline = ContinuousClock.now + grace
        while cachedFull(item) == nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(25))
        }
    }
}
