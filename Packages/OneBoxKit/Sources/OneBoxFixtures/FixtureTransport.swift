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
            return (data, Self.response(for: request, status: status, contentType: contentType))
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
            let chunks = AsyncThrowingStream<Data, any Error> { continuation in
                continuation.yield(data)
                continuation.finish()
            }
            return HTTPStreamResponse(
                response: Self.response(for: request, status: status, contentType: contentType), chunks: chunks)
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

    private static func response(
        for request: URLRequest, status: Int, contentType: String = "text/event-stream"
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url ?? URL(fileURLWithPath: "/"), statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": contentType])!
    }
}
