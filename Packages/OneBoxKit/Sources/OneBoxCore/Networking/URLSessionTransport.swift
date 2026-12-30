import Foundation
import Synchronization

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

    /// stream 发出请求，响应头一到就返回，响应体按网络到达的块陆续交出：
    /// 事件流（`text/event-stream`）按行切开（满 4096 字节也切），方便逐条解析；
    /// 其他响应（视频分段等二进制）原样按块交出，不逐字节读。
    ///
    /// 每个流用一条自己的临时会话（Cookie、缓存同样关着）；读的一方不再读（任务取消或跳出循环）时，
    /// 会话随之作废、连接真的断开。
    public func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        let (stream, continuation) = AsyncThrowingStream<Data, any Error>.makeStream()
        let delegate = StreamDelegate(stream: stream, chunks: continuation)
        let streaming = URLSession(configuration: session.configuration, delegate: delegate, delegateQueue: nil)
        delegate.attach(session: streaming)
        continuation.onTermination = { [weak delegate] termination in
            if case .cancelled = termination { delegate?.abandon() }
        }
        return try await withTaskCancellationHandler {
            try await delegate.start(request: request)
        } onCancel: {
            delegate.cancel()
        }
    }
}

/// StreamDelegate 把一次 `URLSessionDataTask` 的回调接成 `HTTPStreamResponse`：响应头先交出来，响应体按块送。
/// 它只在 `URLSession` 的串行代理队列与调用方之间交接状态，所有共享字段都在 `state` 里加锁。
private final class StreamDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct State {
        var head: CheckedContinuation<HTTPStreamResponse, any Error>?
        var stream: AsyncThrowingStream<Data, any Error>?
        var task: URLSessionTask?
        var session: URLSession?
        var eventStream = false
        var pending = Data()
        var finished = false
    }

    private let chunks: AsyncThrowingStream<Data, any Error>.Continuation
    private let state = Mutex(State())

    init(stream: AsyncThrowingStream<Data, any Error>, chunks: AsyncThrowingStream<Data, any Error>.Continuation) {
        self.chunks = chunks
        super.init()
        state.withLock { $0.stream = stream }
    }

    func attach(session: URLSession) {
        state.withLock { $0.session = session }
    }

    func start(request: URLRequest) async throws -> HTTPStreamResponse {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<HTTPStreamResponse, any Error>) in
            let session: URLSession? = state.withLock { state in
                guard !state.finished, state.head == nil, let session = state.session else { return nil }
                state.head = continuation
                return session
            }
            guard let session else {
                continuation.resume(throwing: CancellationError())
                return
            }
            let task = session.dataTask(with: request)
            let cancelled = state.withLock { state -> Bool in
                if state.finished { return true }
                state.task = task
                return false
            }
            if cancelled {
                task.cancel()
            } else {
                task.resume()
            }
        }
    }

    /// cancel 在读的一方任务取消时调用：还没拿到响应头就按取消收场，并断开连接。
    func cancel() {
        stop(resumingHeadWith: CancellationError())
    }

    /// abandon 在读的一方跳出循环、不再读时调用：响应头已经交出去了，把连接断开就行。
    func abandon() {
        stop(resumingHeadWith: CancellationError())
    }

    private func stop(resumingHeadWith error: any Error) {
        let (head, task, session, stream) = state.withLock {
            state
                -> (
                    CheckedContinuation<HTTPStreamResponse, any Error>?, URLSessionTask?, URLSession?,
                    AsyncThrowingStream<Data, any Error>?
                ) in
            guard !state.finished else { return (nil, nil, nil, nil) }
            state.finished = true
            let head = state.head
            state.head = nil
            let stream = state.stream
            state.stream = nil
            let task = state.task
            state.task = nil
            let session = state.session
            state.session = nil
            return (head, task, session, stream)
        }
        _ = stream
        head?.resume(throwing: error)
        task?.cancel()
        session?.invalidateAndCancel()
    }

    // MARK: URLSessionDataDelegate

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            finish(URLError(.badServerResponse))
            return
        }
        let eventStream = (http.value(forHTTPHeaderField: "Content-Type") ?? "")
            .lowercased().hasPrefix("text/event-stream")
        let (head, stream) = state.withLock {
            state
                -> (
                    CheckedContinuation<HTTPStreamResponse, any Error>?, AsyncThrowingStream<Data, any Error>?
                ) in
            guard !state.finished else { return (nil, nil) }
            state.eventStream = eventStream
            let head = state.head
            state.head = nil
            let stream = state.stream
            state.stream = nil
            return (head, stream)
        }
        guard let head, let stream else {
            completionHandler(.cancel)
            stop(resumingHeadWith: CancellationError())
            return
        }
        head.resume(returning: HTTPStreamResponse(response: http, chunks: stream))
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let pieces = state.withLock { state -> [Data] in
            guard !state.finished else { return [] }
            guard state.eventStream else { return data.isEmpty ? [] : [data] }
            // 事件流按行切开（满 4096 字节也切），与之前逐字节读出来的块一样。
            var pieces: [Data] = []
            for byte in data {
                state.pending.append(byte)
                if byte == 0x0A || state.pending.count >= 4096 {
                    pieces.append(state.pending)
                    state.pending.removeAll(keepingCapacity: true)
                }
            }
            return pieces
        }
        for piece in pieces {
            chunks.yield(piece)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        finish(error)
    }

    private func finish(_ error: (any Error)?) {
        let (head, pending, session, stream) = state.withLock {
            state
                -> (
                    CheckedContinuation<HTTPStreamResponse, any Error>?, Data, URLSession?,
                    AsyncThrowingStream<Data, any Error>?
                ) in
            guard !state.finished else { return (nil, Data(), nil, nil) }
            state.finished = true
            let head = state.head
            state.head = nil
            let pending = state.pending
            state.pending = Data()
            let session = state.session
            state.session = nil
            let stream = state.stream
            state.stream = nil
            return (head, pending, session, stream)
        }
        _ = stream
        if let head {
            head.resume(throwing: error ?? URLError(.badServerResponse))
        } else if let error {
            chunks.finish(throwing: error)
        } else {
            if !pending.isEmpty { chunks.yield(pending) }
            chunks.finish()
        }
        session?.finishTasksAndInvalidate()
    }
}
