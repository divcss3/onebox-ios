import Foundation
import OneBoxCore

/// FixtureTransport 是 `HTTPTransport` 的夹具实现：不碰网络，按 `FixtureRouter` 回放文件。
/// 只给 Debug 的夹具模式与测试用；Release 的 App 不链接它。
public struct FixtureTransport: HTTPTransport {
    /// heartbeatInterval 是事件流在帧送完之后，每隔多久补一个心跳；真服务器也这样做，客户端靠它判断连接还活着。
    public static let heartbeatInterval: Duration = .seconds(10)

    private let router: FixtureRouter
    private let clock: any Clock<Duration>

    public init(router: FixtureRouter, clock: any Clock<Duration> = ContinuousClock()) {
        self.router = router
        self.clock = clock
    }

    public func upload(
        for request: URLRequest, fromFile bodyFile: URL, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        progress?(1.0)
        return try await data(for: request, bodyOverride: try Data(contentsOf: bodyFile))
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await data(for: request, bodyOverride: nil)
    }

    private func data(for request: URLRequest, bodyOverride: Data?) async throws -> (Data, HTTPURLResponse) {
        switch reply(to: request, bodyOverride: bodyOverride) {
        case .body(let status, let data, let contentType, let delay):
            try await wait(delay)
            let body = Self.ranged(data, status: status, request: request)
            return (
                body.data,
                Self.response(for: request, status: body.status, contentType: contentType, headers: body.headers)
            )
        case .frames(let status, let frames, let delay):
            try await wait(delay)
            return (frames.reduce(into: Data()) { $0.append($1) }, Self.response(for: request, status: status))
        case .failure(let code, let delay):
            try await wait(delay)
            throw URLError(code)
        }
    }

    public func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        switch reply(to: request, bodyOverride: nil) {
        case .body(let status, let data, let contentType, let delay):
            try await wait(delay)
            let body = Self.ranged(data, status: status, request: request)
            let chunks = AsyncThrowingStream<Data, any Error> { continuation in
                if !body.data.isEmpty { continuation.yield(body.data) }
                continuation.finish()
            }
            return HTTPStreamResponse(
                response: Self.response(
                    for: request, status: body.status, contentType: contentType, headers: body.headers),
                chunks: chunks)
        case .frames(let status, let frames, let delay):
            try await wait(delay)
            return HTTPStreamResponse(
                response: Self.response(for: request, status: status), chunks: openChunks(frames: frames))
        case .failure(let code, let delay):
            try await wait(delay)
            throw URLError(code)
        }
    }

    /// reply 把请求的方法、路径、头与体交给路由器；路径不含查询串。
    private func reply(to request: URLRequest, bodyOverride: Data?) -> FixtureReply {
        let url = request.url
        let query = url?.query
        return router.reply(
            method: request.httpMethod ?? "GET", path: url?.path ?? "/",
            headers: request.allHTTPHeaderFields ?? [:], body: bodyOverride ?? request.httpBody, query: query)
    }

    private func wait(_ delay: Duration) async throws {
        if delay > .zero { try await clock.sleep(for: delay) }
    }

    /// openChunks 依次送出各帧，然后一直开着、定时送心跳，直到读的一方放手。
    private func openChunks(frames: [Data]) -> AsyncThrowingStream<Data, any Error> {
        let clock = clock
        return AsyncThrowingStream { continuation in
            let task = Task {
                for frame in frames { continuation.yield(frame) }
                while !Task.isCancelled {
                    do { try await clock.sleep(for: Self.heartbeatInterval) } catch { break }
                    continuation.yield(Data(": ping\n\n".utf8))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: 分段响应

    /// RangedBody 是按 Range 切过的一次性响应：切片、状态码与要补的响应头。
    private struct RangedBody {
        let status: Int
        let data: Data
        let headers: [String: String]
    }

    private enum ByteRange {
        case none
        case partial(Range<Int>)
        case unsatisfiable
    }

    /// ranged 像真服务器的 `http.ServeContent`：成功响应带 Range 头就切一段回 206（视频边下边播要靠它），
    /// 其它状态码原样回，不切；没有 Range 头就回整段，并写明支持 Range 与长度。
    private static func ranged(_ data: Data, status: Int, request: URLRequest) -> RangedBody {
        guard status == 200 else {
            return RangedBody(status: status, data: data, headers: [:])
        }
        guard let header = request.value(forHTTPHeaderField: "Range") else {
            return RangedBody(
                status: status, data: data,
                headers: ["Accept-Ranges": "bytes", "Content-Length": String(data.count)])
        }
        switch byteRange(header, total: data.count) {
        case .none:
            return RangedBody(
                status: status, data: data,
                headers: ["Accept-Ranges": "bytes", "Content-Length": String(data.count)])
        case .unsatisfiable:
            return RangedBody(
                status: 416, data: Data(),
                headers: ["Accept-Ranges": "bytes", "Content-Range": "bytes */\(data.count)", "Content-Length": "0"])
        case .partial(let range):
            let slice = data.subdata(in: range)
            return RangedBody(
                status: 206, data: slice,
                headers: [
                    "Accept-Ranges": "bytes",
                    "Content-Range": "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(data.count)",
                    "Content-Length": String(slice.count),
                ])
        }
    }

    private static func byteRange(_ header: String, total: Int) -> ByteRange {
        let trimmed = header.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("bytes=") else { return .none }
        let spec = String(trimmed.dropFirst("bytes=".count)).trimmingCharacters(in: .whitespaces)
        guard !spec.contains(",") else { return .none }
        let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return .none }
        let startText = String(parts[0]).trimmingCharacters(in: .whitespaces)
        let endText = String(parts[1]).trimmingCharacters(in: .whitespaces)
        if startText.isEmpty {
            guard let suffix = Int(endText), suffix > 0, total > 0 else { return .unsatisfiable }
            return .partial(max(0, total - suffix)..<total)
        }
        guard let start = Int(startText), start >= 0 else { return .none }
        guard start < total else { return .unsatisfiable }
        if endText.isEmpty { return .partial(start..<total) }
        guard let parsed = Int(endText), parsed >= start else { return .unsatisfiable }
        return .partial(start..<(min(parsed, total - 1) + 1))
    }

    private static func response(
        for request: URLRequest, status: Int, contentType: String = "text/event-stream",
        headers: [String: String] = [:]
    ) -> HTTPURLResponse {
        var fields = headers
        fields["Content-Type"] = contentType
        return HTTPURLResponse(
            url: request.url ?? URL(fileURLWithPath: "/"), statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: fields)!
    }
}
