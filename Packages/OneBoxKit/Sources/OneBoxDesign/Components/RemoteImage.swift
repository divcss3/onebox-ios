import OneBoxCore
import SwiftUI
import UIKit

/// RemoteImageCache 是这次登录里取过的服务器图片的内存缓存：图片要带凭据才取得到（所以不能交给 `AsyncImage`），
/// 取到的存在内存里，系统内存吃紧时自己会清；同一张图同时被要多次只发一次请求；
/// 取失败不记住（下次进来还会再试）。它挂在 `ToolContext` 上，换人登录时随上下文一起丢掉，不会把上一个人的图留给下一个人。
@MainActor
public final class RemoteImageCache {
    /// maxCost 是缓存占用的上限（字节，按解码后的像素算）：「地点」详情页的大图一张就有十几 MB，不设上限，一路翻下去内存会一直涨。
    private static let maxCost = 256 * 1024 * 1024

    private let cache = NSCache<NSString, UIImage>()
    private var inflight: [String: Task<UIImage?, Never>] = [:]

    public init() {
        cache.totalCostLimit = Self.maxCost
    }

    /// cached 只看内存里有没有，不发请求也不等：需要立刻拿到图的地方（「地点」详情页飞出去的第一帧）用它。
    public func cached(at path: String, query: [URLQueryItem] = []) -> UIImage? {
        cache.object(forKey: Self.key(path: path, query: query) as NSString)
    }

    /// image 取 `path`（`/api` 之后的路径，如 `/files/thumb/Ab1234`）加 `query` 的图；取失败或不是图片就是 nil。
    /// 路径里不能带 `?`：由查询串决定内容的图（如静态地图的中心与缩放）把参数放进 `query`，不同的查询串是不同的图。
    public func image(at path: String, query: [URLQueryItem] = [], using api: APIClient) async -> UIImage? {
        let key = Self.key(path: path, query: query)
        if let cached = cache.object(forKey: key as NSString) { return cached }
        if let running = inflight[key] { return await running.value }
        let task = Task { () -> UIImage? in
            guard let data = try? await api.download(path, query: query), let image = UIImage(data: data) else {
                return nil
            }
            return image
        }
        inflight[key] = task
        let image = await task.value
        inflight[key] = nil
        if let image { cache.setObject(image, forKey: key as NSString, cost: Self.cost(of: image)) }
        return image
    }

    private static func cost(of image: UIImage) -> Int {
        Int(image.size.width * image.scale * image.size.height * image.scale * 4)
    }

    private static func key(path: String, query: [URLQueryItem]) -> String {
        guard !query.isEmpty else { return path }
        return path + "?" + query.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&")
    }

    /// clear 丢掉全部缓存。
    public func clear() {
        cache.removeAllObjects()
    }
}

/// RemoteImage 显示服务器上的一张图（经 `ToolContext.api` 带凭据取，内存缓存）：取的时候是一块淡底，取失败是一个占位图标。
/// 它只负责这一块的内容，大小与圆角由调用方用 `.frame`、`.clipShape` 决定。
public struct RemoteImage: View {
    private enum Phase {
        case loading
        case loaded(UIImage)
        case failed
    }

    private let path: String
    private let contentMode: ContentMode

    @Environment(\.toolContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    @State private var phase = Phase.loading

    public init(path: String, contentMode: ContentMode = .fit) {
        self.path = path
        self.contentMode = contentMode
    }

    public var body: some View {
        ZStack {
            switch phase {
            case .loaded(let image):
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            case .loading:
                Token.shade.opacity(ShadeLevel.faint.opacity(in: colorScheme))
            case .failed:
                Token.shade.opacity(ShadeLevel.faint.opacity(in: colorScheme))
                Image(systemName: "photo")
                    .foregroundStyle(.inkMuted)
                    .accessibilityLabel("图片加载失败")
            }
        }
        .task(id: path) { await load() }
    }

    private func load() async {
        guard let context else {
            phase = .failed
            return
        }
        phase = .loading
        if let image = await context.images.image(at: path, using: context.api) {
            phase = .loaded(image)
        } else if !Task.isCancelled {
            phase = .failed
        }
    }
}
