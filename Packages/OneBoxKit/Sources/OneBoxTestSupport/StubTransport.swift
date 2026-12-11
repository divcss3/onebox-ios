import Foundation
import OneBoxCore
import Synchronization

/// StubOutcome 是桩对一次请求的回应方式。
public enum StubOutcome: Sendable {
    /// response 回一个完整的响应。
    case response(status: Int, headers: [String: String], body: Data)
    /// failure 让传输层抛错，模拟断网、超时这类根本没有响应的情况。
    case failure(any Error)
    /// hang 一直不回应，直到请求被取消；用来测超时与取消。
    case hang
    /// stream 回响应头并交给测试手动喂响应体（事件流）。
    case stream(StubStream)
}

extension StubOutcome {
    /// ok 回成功的信封 `{"code":0,"message":"ok","data":…}`。
    public static func ok(_ data: JSONValue = .null, headers: [String: String] = [:]) -> StubOutcome {
        envelope(status: 200, code: 0, message: "ok", data: data, headers: headers)
    }

    /// apiFailure 回失败的信封，`code` 缺省与 HTTP 状态码一致（服务器的惯例）。
    public static func apiFailure(
        status: Int, message: String, code: Int? = nil, data: JSONValue = .null, headers: [String: String] = [:]
    ) -> StubOutcome {
        envelope(status: status, code: code ?? status, message: message, data: data, headers: headers)
    }

    /// json 回一段原样的 JSON 文本（用来造「不是信封」的 JSON）。
    public static func json(_ body: String, status: Int = 200, headers: [String: String] = [:]) -> StubOutcome {
        text(body, status: status, contentType: "application/json", headers: headers)
    }

    /// text 回一段原样的文本，比如代理的 HTML 错误页。
    public static func text(
        _ text: String, status: Int, contentType: String = "text/plain; charset=utf-8", headers: [String: String] = [:]
    ) -> StubOutcome {
        bytes(Data(text.utf8), status: status, contentType: contentType, headers: headers)
    }

    /// bytes 回一段原样的字节，比如图片。
    public static func bytes(
        _ data: Data, status: Int = 200, contentType: String = "application/octet-stream",
        headers: [String: String] = [:]
    ) -> StubOutcome {
        .response(
            status: status, headers: headers.merging(["Content-Type": contentType]) { mine, _ in mine }, body: data)
    }

    private static func envelope(
        status: Int, code: Int, message: String, data: JSONValue, headers: [String: String]
    ) -> StubOutcome {
        let body: JSONValue = ["code": .number(Double(code)), "message": .string(message), "data": data]
        // 编码一个 JSONValue 不会失败；失败说明桩自己坏了，直接让测试崩出来。
        let bytes = try! JSONEncoder().encode(body)
        return .bytes(bytes, status: status, contentType: "application/json", headers: headers)
    }
}

/// StubStream 是一条由测试手动喂数据的响应体：什么时候来哪一块、什么时候结束或出错，都由测试决定。
public final class StubStream: Sendable {
    public let status: Int
    public let headers: [String: String]

    private let stream: AsyncThrowingStream<Data, any Error>
    private let continuation: AsyncThrowingStream<Data, any Error>.Continuation
    private let abandoned: Flag

    public init(status: Int = 200, headers: [String: String] = ["Content-Type": "text/event-stream"]) {
        let (stream, continuation) = AsyncThrowingStream<Data, any Error>.makeStream()
        let abandoned = Flag()
        continuation.onTermination = { termination in
            if case .cancelled = termination { abandoned.set() }
        }
        self.status = status
        self.headers = headers
        self.stream = stream
        self.continuation = continuation
        self.abandoned = abandoned
    }

    /// push 送出一块字节；块的边界由测试决定，可以落在多字节字符或一行的中间。
    public func push(_ text: String) { continuation.yield(Data(text.utf8)) }
    public func push(_ data: Data) { continuation.yield(data) }

    /// finish 让服务器正常关闭这条流。
    public func finish() { continuation.finish() }

    /// fail 让这条流读到一半断掉。
    public func fail(_ error: any Error) { continuation.finish(throwing: error) }

    /// wasAbandoned 表示读的一方放弃了这条流（任务被取消，或者不再读取）；用来断言「调用方一关就真的断开了连接」。
    public var wasAbandoned: Bool { abandoned.isSet }

    fileprivate func chunks() -> AsyncThrowingStream<Data, any Error> { stream }
}

/// StubTransportError 说明桩为什么没法回应。
public enum StubTransportError: Error, CustomStringConvertible {
    /// noStub 是请求没有对应的桩：测试忘了设置，或者代码请求了不该请求的路径。
    case noStub(String)
    /// wrongKind 是桩的种类与请求的种类不匹配（事件流的桩被一次普通请求命中）。
    case wrongKind(String)

    public var description: String {
        switch self {
        case .noStub(let request): "StubTransport：没有为 \(request) 设置桩"
        case .wrongKind(let request): "StubTransport：\(request) 的桩是事件流，却被普通请求命中"
        }
    }
}

/// StubTransport 是测试用的传输层：按「方法 + 路径」回预设的响应，并记录收到的每一个请求，
/// 用来断言路径、方法、请求头、请求体。同一个路由可以依次设置多个回应，用完最后一个后一直重复它。
public final class StubTransport: HTTPTransport {
    /// SentRequest 是传输层收到的一个请求。
    public struct SentRequest: Sendable {
        public let urlRequest: URLRequest
        /// isStream 表示这是一次事件流请求（走 `stream(for:)`）。
        public let isStream: Bool

        public var method: String { urlRequest.httpMethod ?? "GET" }

        /// path 是已编码的路径，不含查询串，如 `/api/items`。
        public var path: String {
            urlRequest.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.percentEncodedPath } ?? ""
        }

        /// query 是已编码的查询串，没有时为 nil。
        public var query: String? {
            urlRequest.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.percentEncodedQuery }
        }

        public var url: URL? { urlRequest.url }
        public var body: Data? { urlRequest.httpBody }
        public var bodyText: String? { body.map { String(decoding: $0, as: UTF8.self) } }

        /// header 读请求头，名字不分大小写。
        public func header(_ name: String) -> String? { urlRequest.value(forHTTPHeaderField: name) }
    }

    private struct State {
        var routes: [String: [StubOutcome]] = [:]
        var sent: [SentRequest] = []
        var unstubbed: [String] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// stub 为「方法 + 路径」追加一个回应；路径不含查询串，写已编码的形式（如 `/api/items`）。
    public func stub(_ method: String, _ path: String, _ outcome: StubOutcome) {
        state.withLock { $0.routes["\(method) \(path)", default: []].append(outcome) }
    }

    /// restub 把「方法 + 路径」已有的回应整个换成这些，已收到的请求记录不动。
    /// 用在测试中途服务器的行为变了的时候（网络恢复了、口令被换了）：只追加的话，旧回应会排在新回应前面先被用掉。
    public func restub(_ method: String, _ path: String, _ outcomes: StubOutcome...) {
        state.withLock { $0.routes["\(method) \(path)"] = outcomes }
    }

    /// sent 是收到的全部请求，按先后排列。
    public var sent: [SentRequest] { state.withLock { $0.sent } }

    /// lastRequest 是最近一个请求。
    public var lastRequest: SentRequest? { state.withLock { $0.sent.last } }

    /// requests 是发给「方法 + 路径」的全部请求。
    public func requests(_ method: String, _ path: String) -> [SentRequest] {
        sent.filter { $0.method == method && $0.path == path }
    }

    /// unstubbed 是没有桩可回应的请求（「方法 路径」），空才说明代码只请求了测试预期的路径。
    public var unstubbed: [String] { state.withLock { $0.unstubbed } }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        switch try outcome(for: request, isStream: false) {
        case .response(let status, let headers, let body):
            return (body, Self.response(for: request, status: status, headers: headers))
        case .failure(let error):
            throw error
        case .hang:
            try await Self.hang()
        case .stream:
            throw StubTransportError.wrongKind(Self.describe(request))
        }
    }

    public func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        switch try outcome(for: request, isStream: true) {
        case .stream(let stub):
            return HTTPStreamResponse(
                response: Self.response(for: request, status: stub.status, headers: stub.headers), chunks: stub.chunks()
            )
        case .response(let status, let headers, let body):
            let chunks = AsyncThrowingStream<Data, any Error> { continuation in
                continuation.yield(body)
                continuation.finish()
            }
            return HTTPStreamResponse(
                response: Self.response(for: request, status: status, headers: headers), chunks: chunks)
        case .failure(let error):
            throw error
        case .hang:
            try await Self.hang()
        }
    }

    private func outcome(for request: URLRequest, isStream: Bool) throws -> StubOutcome {
        let sent = SentRequest(urlRequest: request, isStream: isStream)
        let key = "\(sent.method) \(sent.path)"
        return try state.withLock { state in
            state.sent.append(sent)
            guard var queue = state.routes[key], !queue.isEmpty else {
                state.unstubbed.append(key)
                throw StubTransportError.noStub(key)
            }
            let outcome = queue.count > 1 ? queue.removeFirst() : queue[0]
            state.routes[key] = queue
            return outcome
        }
    }

    private static func hang() async throws -> Never {
        // 睡到被取消为止；一整天足够长，任何测试都等不到它自己醒。
        try await Task.sleep(for: .seconds(86_400))
        throw CancellationError()
    }

    private static func response(for request: URLRequest, status: Int, headers: [String: String]) -> HTTPURLResponse {
        // 请求总带着 URL，状态码也是测试给的合法值；对不上说明测试本身写错了。
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    private static func describe(_ request: URLRequest) -> String {
        "\(request.httpMethod ?? "GET") \(request.url?.path ?? "")"
    }
}

/// Flag 是一个只会从假变真的开关，线程安全。
final class Flag: Sendable {
    private let value = Mutex(false)

    func set() { value.withLock { $0 = true } }

    var isSet: Bool { value.withLock { $0 } }
}
