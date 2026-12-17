import SwiftUI
import UIKit

/// PhotoQuality 是「照片」画多大：地图气泡与底部缩略图条用 `tiny`，网格用 `grid`，详情页用 `full`。数字是短边的像素数。
enum PhotoQuality: Hashable, Sendable {
    case tiny, grid, full

    var shortSide: CGFloat {
        switch self {
        case .tiny: 168
        case .grid: 420
        case .full: 1200
        }
    }
}

/// MockPhotoStore 把程序画的「照片」缓存起来：画图在后台线程做，同一张同一档只画一次；
/// 缓存有内存上限，页面翻过去的大图会被系统回收，再翻回来重画一遍（画一张只要几十毫秒）。
@MainActor
final class MockPhotoStore {
    static let shared = MockPhotoStore()

    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 120 * 1024 * 1024
        return cache
    }()
    private var inflight: [String: Task<UIImage, Never>] = [:]

    private func key(_ item: MediaItem, _ quality: PhotoQuality) -> NSString {
        "\(item.id)#\(quality.shortSide)" as NSString
    }

    /// cached 只看缓存，不画；视图在创建时先问它，命中了就不闪一下占位色。
    func cached(_ item: MediaItem, _ quality: PhotoQuality) -> UIImage? {
        cache.object(forKey: key(item, quality))
    }

    /// bestCached 取已有的最清楚的一张（至少是 `quality` 这一档以下的某一档）：详情页大图还没画好时，先拿网格的小图顶着。
    func bestCached(_ item: MediaItem, upTo quality: PhotoQuality) -> UIImage? {
        let order: [PhotoQuality] = [.full, .grid, .tiny]
        guard let start = order.firstIndex(of: quality) else { return nil }
        return order[start...].lazy.compactMap { self.cached(item, $0) }.first
    }

    func image(_ item: MediaItem, _ quality: PhotoQuality) async -> UIImage {
        let storeKey = key(item, quality)
        if let hit = cache.object(forKey: storeKey) { return hit }
        let name = storeKey as String
        if let running = inflight[name] { return await running.value }
        let spec = item.scene
        let width = Int((spec.aspect < 1 ? quality.shortSide : quality.shortSide * spec.aspect).rounded())
        let task = Task.detached(priority: .userInitiated) { MockPhotoPainter.render(spec, pixelWidth: width) }
        inflight[name] = task
        let image = await task.value
        inflight[name] = nil
        cache.setObject(image, forKey: storeKey, cost: Int(image.size.width * image.size.height) * 4)
        return image
    }

    /// prepareForViewer 在打开详情之前把照片备好，让飞出去的第一帧就是真图：网格那一档一定先画好（几毫秒到十几毫秒），
    /// 大图最多再等 `timeout`——来不及就用网格档起飞，大图留在后台继续画，飞完再换。
    func prepareForViewer(_ item: MediaItem, timeout: Duration = .milliseconds(100)) async {
        if cached(item, .full) != nil { return }
        if bestCached(item, upTo: .grid) == nil { _ = await image(item, .grid) }
        Task { _ = await image(item, .full) }
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while cached(item, .full) == nil, clock.now < deadline {
            // 被取消时 sleep 立刻抛错，不返回会空转到截止时间。
            guard (try? await Task.sleep(for: .milliseconds(5))) != nil else { return }
        }
    }
}

/// MockPhotoView 显示一张程序画的「照片」，居中裁满给它的框：框是方的（网格、气泡）就裁成方的，框与长宽比一致（详情页）就完整显示。
/// 没画好之前先用缓存里较小的一档，再没有就是一块淡淡的底色。
struct MockPhotoView: View {
    let item: MediaItem
    let quality: PhotoQuality
    @State private var image: UIImage?

    init(_ item: MediaItem, quality: PhotoQuality) {
        self.item = item
        self.quality = quality
        _image = State(initialValue: MockPhotoStore.shared.bestCached(item, upTo: quality))
    }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.shade.opacity(0.08))
                }
            }
            .clipped()
            .task(id: item.id) {
                image = MockPhotoStore.shared.bestCached(item, upTo: quality)
                if let image, MockPhotoStore.shared.cached(item, quality) === image { return }
                image = await MockPhotoStore.shared.image(item, quality)
            }
    }
}
