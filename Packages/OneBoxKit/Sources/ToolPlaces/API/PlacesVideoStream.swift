@preconcurrency import AVFoundation
import Foundation
import OneBoxCore
import Synchronization
import UniformTypeIdentifiers

/// PlacesVideoStream 是一段视频的边下边播来源：给 AVPlayer 一个自定义协议的地址，播放器要哪一段，
/// 就带着门禁令牌与会话令牌向服务器取哪一段（`GET /api/places/media/<编号>/file` 支持 Range），边收边交给播放器。
/// `resourceLoader` 只弱引用 delegate，调用方要一直拿着它（`PlacesPlayerModel` 持有）。
final class PlacesVideoStream: NSObject, @unchecked Sendable {
    /// scheme 是交给 AVURLAsset 的自定义协议：AVPlayer 见到它不会自己去请求，而是把要的字节交给 delegate 处理。
    static let scheme = "onebox-places-video"
    /// rangeTimeout 是每一段分段请求等响应头的时限：展示文件一般几十 MB，慢网络上也要给足时间。
    static let rangeTimeout: Duration = .seconds(300)

    private let client: APIClient
    private let path: String
    private let query: [URLQueryItem]
    private let assetURL: URL
    private let queue = DispatchQueue(label: "dev.onebox.places.video-stream")
    private let state = Mutex(State())

    private struct Running: Sendable {
        let id: Int
        let handle: RequestHandle
    }

    private struct State: Sendable {
        var running: [ObjectIdentifier: Running] = [:]
        var nextID = 0
        var failureMessage = ""
    }

    init(client: APIClient, item: MediaItem) {
        self.client = client
        path = item.filePath
        query = item.revisionQuery
        assetURL = Self.assetURL(for: item)
        super.init()
    }

    deinit {
        let handles = state.withLock { state -> [RequestHandle] in
            let handles = state.running.values.map(\.handle)
            state.running.removeAll()
            return handles
        }
        for handle in handles { handle.cancel() }
    }

    /// failureMessage 是服务器最近一次给的理由（或网络失败的话），播放器拿它当失败提示；没失败过是空串。
    var failureMessage: String { state.withLock { $0.failureMessage } }

    /// makeAsset 建一个挂好这个加载器的资产；自定义协议的地址只是播放器认这一段的身份，
    /// 真正的路径与修订号查询放在这里，不用从地址里反解。
    func makeAsset() -> AVURLAsset {
        let asset = AVURLAsset(url: assetURL)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    /// assetURL 只是给 AVPlayer 的标识地址：自定义协议加编号与修订号，库里换了文件就是新的一个。
    static func assetURL(for item: MediaItem) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "media"
        components.path = "/\(item.id).mp4"
        components.queryItems = item.revisionQuery
        return components.url ?? URL(fileURLWithPath: "/")
    }

    // MARK: 响应头与分段的换算

    /// rangeHeader 把播放器要的起点与长度写成 Range 头：要整段到尾就不写终点；
    /// 长度为零时也当作要到尾（交给服务器决定给多少）。
    static func rangeHeader(offset: Int64, length: Int, toEnd: Bool) -> String {
        if toEnd || length <= 0 { return "bytes=\(offset)-" }
        return "bytes=\(offset)-\(offset + Int64(length) - 1)"
    }

    /// totalLength 是资源的总字节数：206 的 `Content-Range: bytes a-b/total` 里有；
    /// 整段 200 的 `Content-Length` 才是总长，206 的 Content-Length 只是这一段的长度，不能当总长。
    static func totalLength(contentRange: String?, statusCode: Int, contentLength: String?) -> Int64? {
        if let contentRange, let slash = contentRange.lastIndex(of: "/") {
            let total = String(contentRange[contentRange.index(after: slash)...])
                .trimmingCharacters(in: .whitespaces)
            if let value = Int64(total), value > 0 { return value }
        }
        guard statusCode == 200, let contentLength, let value = Int64(contentLength), value > 0 else { return nil }
        return value
    }

    /// contentType 给播放器报内容类型：展示副本总是 MP4，响应头不是视频类型（夹具里是 JSON）时也按 MP4 报。
    static func contentType(mime: String?) -> String {
        let head = (mime ?? "").split(separator: ";").first.map {
            String($0).trimmingCharacters(in: .whitespaces).lowercased()
        }
        if let head, head.hasPrefix("video/"), let type = UTType(mimeType: head) { return type.identifier }
        return UTType.mpeg4Movie.identifier
    }

    // MARK: 分段请求

    private func serve(_ box: LoadingRequestBox, id: Int, handle: RequestHandle) async {
        let request = box.request
        let key = ObjectIdentifier(request)
        defer {
            state.withLock { state in
                if state.running[key]?.id == id { state.running[key] = nil }
            }
        }
        guard !Task.isCancelled, !handle.isCancelled else { return }

        let dataRequest = request.dataRequest
        let offset = max(0, dataRequest?.requestedOffset ?? 0)
        let toEnd = dataRequest?.requestsAllDataToEndOfResource ?? false
        // 只要内容信息的请求（没有 dataRequest）只拿开头两个字节换响应头。
        let requestedLength = dataRequest?.requestedLength ?? 2
        let range = Self.rangeHeader(offset: offset, length: requestedLength, toEnd: toEnd)

        let head: HTTPStreamResponse
        do {
            head = try await client.streamDownload(
                path, query: query, headers: ["Range": range], options: RequestOptions(timeout: Self.rangeTimeout))
        } catch {
            guard !Task.isCancelled, !handle.isCancelled, !(error is CancellationError) else { return }
            recordFailure(Self.message(for: error))
            request.finishLoading(with: error)
            return
        }
        guard !Task.isCancelled, !handle.isCancelled else { return }

        let response = head.response
        if let info = request.contentInformationRequest {
            info.contentType = Self.contentType(mime: response.value(forHTTPHeaderField: "Content-Type"))
            if let total = Self.totalLength(
                contentRange: response.value(forHTTPHeaderField: "Content-Range"),
                statusCode: response.statusCode,
                contentLength: response.value(forHTTPHeaderField: "Content-Length"))
            {
                info.contentLength = total
            }
            info.isByteRangeAccessSupported =
                response.statusCode == 206
                || (response.value(forHTTPHeaderField: "Accept-Ranges")?.lowercased().contains("bytes") ?? false)
        }

        guard let dataRequest else {
            // 只要内容信息（类型、总长、支不支持 Range）的请求：回完头就结束，响应流随之放掉、连接断开。
            request.finishLoading()
            return
        }

        // 服务器若忽略 Range 回了整段 200，要自己跳过前面的字节；206 的正文从要的起点开始。
        var skip: Int64 = response.statusCode == 200 ? offset : 0
        var left: Int64? =
            dataRequest.requestsAllDataToEndOfResource || dataRequest.requestedLength <= 0
            ? nil : Int64(dataRequest.requestedLength)
        var cancelled = false
        do {
            for try await chunk in head.chunks {
                if Task.isCancelled || handle.isCancelled {
                    cancelled = true
                    break
                }
                var piece = chunk
                if skip > 0 {
                    let dropped = Int(min(skip, Int64(piece.count)))
                    piece = Data(piece.dropFirst(dropped))
                    skip -= Int64(dropped)
                    if piece.isEmpty { continue }
                }
                if let remaining = left {
                    if remaining <= 0 { break }
                    if Int64(piece.count) > remaining { piece = Data(piece.prefix(Int(remaining))) }
                    left = remaining - Int64(piece.count)
                }
                if !piece.isEmpty { dataRequest.respond(with: piece) }
                if left == 0 { break }
            }
        } catch {
            guard !Task.isCancelled, !handle.isCancelled, !(error is CancellationError) else { return }
            recordFailure(Self.message(for: error))
            request.finishLoading(with: error)
            return
        }
        guard !cancelled, !Task.isCancelled, !handle.isCancelled else { return }
        if let left, left > 0 {
            let error = URLError(.networkConnectionLost)
            recordFailure(Self.message(for: error))
            request.finishLoading(with: error)
        } else {
            request.finishLoading()
        }
    }

    private static func message(for error: any Error) -> String {
        if let api = error as? ApiError { return api.message }
        if let url = error as? URLError {
            return url.code == .timedOut ? Messages.requestTimeout : Messages.networkFailure
        }
        return PlacesCopy.videoUnplayable
    }

    private func recordFailure(_ message: String) {
        guard !message.isEmpty else { return }
        state.withLock { if $0.failureMessage.isEmpty { $0.failureMessage = message } }
    }
}

extension PlacesVideoStream: AVAssetResourceLoaderDelegate {
    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        let key = ObjectIdentifier(loadingRequest)
        let handle = RequestHandle()
        let id = state.withLock { state -> Int in
            state.nextID += 1
            state.running[key] = Running(id: state.nextID, handle: handle)
            return state.nextID
        }
        let box = LoadingRequestBox(request: loadingRequest)
        let task = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await self.serve(box, id: id, handle: handle)
        }
        handle.attach(task)
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        let key = ObjectIdentifier(loadingRequest)
        let handle = state.withLock { state -> RequestHandle? in
            state.running.removeValue(forKey: key)?.handle
        }
        handle?.cancel()
    }
}

/// LoadingRequestBox 让非 Sendable 的 AVAssetResourceLoadingRequest 能进并发任务；
/// 它只被这一条请求自己的任务用，取消经 `RequestHandle` 传进去。
private struct LoadingRequestBox: @unchecked Sendable {
    let request: AVAssetResourceLoadingRequest
}

/// RequestHandle 串起一条分段请求的取消：`didCancel` 或加载器释放时取消还在路上的任务；
/// 任务可能晚一步才挂上来（先登记请求再起任务），挂上时若已经取消就立刻取消。
private final class RequestHandle: @unchecked Sendable {
    private let cancelled = Mutex(false)
    private let task = Mutex<Task<Void, Never>?>(nil)

    var isCancelled: Bool { cancelled.withLock { $0 } }

    func attach(_ newTask: Task<Void, Never>) {
        let alreadyCancelled = cancelled.withLock { value -> Bool in
            task.withLock { $0 = newTask }
            return value
        }
        if alreadyCancelled { newTask.cancel() }
    }

    func cancel() {
        let running = cancelled.withLock { value -> Task<Void, Never>? in
            value = true
            return task.withLock { $0 }
        }
        running?.cancel()
    }
}
