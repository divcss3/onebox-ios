import Foundation
import OSLog

/// 事件流（SSE）：服务器一直开着连接，一有变化就推一条。
///
/// 这是 `APIClient` 里唯一不是「一问一答」的调用：边收边处理，没有总时限，只按「多久没动静」判断断线。
/// 系统自带的事件源带不了自定义请求头，出错时也读不到响应体里的话，所以自己解析。
/// 断线之后要不要重连、从哪里接着读，是调用方的事。
extension APIClient {
    /// events 读一条事件流，把每个事件的 `data:` 按 JSON 解码成 `Payload` 交出来。
    ///
    /// - 服务器关掉流：序列正常结束；出错（连不上、读到一半断了、太久没有动静、服务器回了错误）：以 `ApiError` 结束。
    /// - 读的一方不再读（任务取消或跳出循环）：连接随之放弃，之后什么都不会再送出来。
    /// - 解不了的事件（不是 JSON、形状不对）跳过，不拖垮整条流。
    /// - `onOpen` 在响应头到了、连上了的时候调用，那时还没有任何数据。
    public func events<Payload: Decodable & Sendable>(
        _ path: String,
        query: [URLQueryItem] = [],
        as type: Payload.Type = Payload.self,
        options: StreamOptions = StreamOptions(),
        onOpen: (@Sendable () -> Void)? = nil
    ) -> AsyncThrowingStream<Payload, any Error> {
        let raw = rawEvents(path, query: query, options: options, onOpen: onOpen)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await text in raw {
                        guard let payload = try? JSONDecoder().decode(Payload.self, from: Data(text.utf8)) else {
                            // 一条坏事件不该拖垮整条流，但它说明服务器或代理出了问题，要留下痕迹；内容不记，可能含用户的数据。
                            Self.diagnostics.warning("跳过了一条无法解析的事件：\(path, privacy: .public)")
                            continue
                        }
                        continuation.yield(payload)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// rawEvents 与 `events` 一样，但把每个事件的 `data:` 原文交出来，由调用方自己解析。
    public func rawEvents(
        _ path: String,
        query: [URLQueryItem] = [],
        options: StreamOptions = StreamOptions(),
        onOpen: (@Sendable () -> Void)? = nil
    ) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.readEvents(path, query: query, options: options, onOpen: onOpen) { payload in
                        continuation.yield(payload)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static let diagnostics = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "dev.onebox.app", category: "stream")

    /// StreamSignal 是一条连接上发生的事。网络读取、空闲计时都往同一个队列里放，由读取循环一个一个处理：
    /// 这样「超时」与「来了数据」不会在两个地方抢着改状态。
    private enum StreamSignal: Sendable {
        case opened(HTTPURLResponse)
        case chunk(Data)
        case ended
        case failed
        case idle
    }

    private func readEvents(
        _ path: String, query: [URLQueryItem], options: StreamOptions, onOpen: (@Sendable () -> Void)?,
        emit: (String) -> Void
    ) async throws {
        try Task.checkCancellation()
        let request = try await makeRequest(
            .get, path, query: query, body: .none, accept: "text/event-stream", timeout: options.idleTimeout * 2)
        let started = ContinuousClock.now
        var status: Int?
        defer {
            log.record(
                RequestLogEntry(
                    method: "GET", path: Self.apiBase + path, status: status,
                    milliseconds: Self.milliseconds(since: started)))
        }

        let (signals, sink) = AsyncStream<StreamSignal>.makeStream()
        let transport = transport
        let reader = Task {
            do {
                let head = try await transport.stream(for: request)
                sink.yield(.opened(head.response))
                for try await chunk in head.chunks { sink.yield(.chunk(chunk)) }
                sink.yield(.ended)
            } catch {
                sink.yield(.failed)
            }
        }
        let timer = IdleTimer(clock: clock, limit: options.idleTimeout) { sink.yield(.idle) }
        defer {
            timer.stop()
            reader.cancel()
        }
        // 连上之前也在计时：一个迟迟不回话的服务器，与一条中途沉默的连接一样是断了。
        timer.restart()

        var parser = SSEParser()
        var failedResponse: HTTPURLResponse?
        var failedBody = Data()
        for await signal in signals {
            switch signal {
            case .opened(let response):
                status = response.statusCode
                await noteRenewedGateToken(in: response)
                if (200..<300).contains(response.statusCode) {
                    onOpen?()
                } else {
                    failedResponse = response
                }
            case .chunk(let data):
                // 心跳也是字节：只要还有字节在到，连接就是活的。
                timer.restart()
                if failedResponse != nil {
                    failedBody.append(data)
                } else {
                    for payload in try parser.feed(data) { emit(payload) }
                }
            case .ended:
                guard let response = failedResponse else { return }
                throw await reported(
                    failure(from: failedBody, response: response),
                    skipUnauthorizedHandler: options.skipUnauthorizedHandler)
            case .failed, .idle:
                throw ApiError(status: 0, message: Messages.streamBroken)
            }
        }
        // 队列自己不会结束：走到这里只可能是读的一方取消了任务。
        throw CancellationError()
    }
}
