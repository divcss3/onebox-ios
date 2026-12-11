import Foundation

/// URLSessionTransport 是真正走网络的传输层，用系统的 `URLSession`。
///
/// 会话是临时的，而且彻底关掉 Cookie 与缓存：App 的身份只靠请求头里的令牌，
/// 不能让系统悄悄替我们存一个 Cookie，也不能把别人的响应当缓存回给下一个请求。
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    /// init 的 `configuration` 只给测试用（换进 `URLProtocol` 桩）；缺省是临时配置，不管传什么，Cookie 与缓存都会被关掉。
    public init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // 没网时立刻失败并告诉用户，而不是悄悄挂起等网络回来。
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    /// configuration 是会话实际生效的配置；只给测试核对 Cookie 与缓存确实关着。
    var configuration: URLSessionConfiguration { session.configuration }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    /// stream 发出请求，响应头一到就返回，响应体作为一串数据块慢慢交出。
    ///
    /// 响应必须带 `Content-Type`（事件流是 `text/event-stream`，OneBox 的两个事件流接口都带）：
    /// 没有它时系统要等嗅探出类型才把响应交出来，一条一直开着的连接会因此卡到请求超时。
    public func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let chunks = AsyncThrowingStream<Data, any Error> { continuation in
            // 读的一方放弃（取消任务或不再读）时取消这个任务，系统随之断开连接。
            let pump = Task {
                do {
                    // 系统只给逐字节的序列；攒到换行或一小块再交出去。事件都以换行结尾，心跳也是，不会憋住。
                    var pending = Data()
                    for try await byte in bytes {
                        pending.append(byte)
                        if byte == 0x0A || pending.count >= 4096 {
                            continuation.yield(pending)
                            pending.removeAll(keepingCapacity: true)
                        }
                    }
                    if !pending.isEmpty { continuation.yield(pending) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in pump.cancel() }
        }
        return HTTPStreamResponse(response: http, chunks: chunks)
    }
}
