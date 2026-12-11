import Foundation
import Synchronization

/// StubNetwork 是给 `URLSessionTransport` 的测试用的假「网络」：请求走真的 `URLSession`，但在系统的协议层就被截住，
/// 不碰网卡、不开端口，回答由测试事先登记。
///
/// 每个实例有自己的主机名，登记簿也是各自的：测试并行跑时互不串话。
/// 与 `StubTransport` 的分工：那个替掉整个传输层，用来测 `APIClient`；这个只替掉网络，用来测传输层自己。
///
/// 流式回答要带 `Content-Type`（如 `text/event-stream`）：响应头里没有它时，系统会等嗅探出类型才把响应交出来，
/// 一条一直开着的连接就会卡到请求超时。真实服务器的事件流都带它。
public final class StubNetwork: Sendable {
    /// Ending 是送完回答的内容之后，这条连接怎么收场。
    public enum Ending: Sendable {
        /// 送完就正常结束。
        case finish
        /// 送完不结束，一直开着，直到读的一方放弃，或测试用 `end(_:)` 收场。
        case hold
        /// 送完以网络错误断开。
        case fail(URLError.Code)
    }

    /// Reply 是对一个请求的回答。
    public struct Reply: Sendable {
        public var status: Int
        public var headers: [String: String]
        public var chunks: [Data]
        public var ending: Ending
        /// false 时回答的是一个不带状态码的普通 `URLResponse`，用来验证传输层不会把它当成 HTTP。
        public var isHTTP: Bool

        public init(
            status: Int = 200, headers: [String: String] = [:], chunks: [Data] = [], ending: Ending = .finish,
            isHTTP: Bool = true
        ) {
            self.status = status
            self.headers = headers
            self.chunks = chunks
            self.ending = ending
            self.isHTTP = isHTTP
        }

        /// text 是一条只有一块文本的回答。
        public static func text(_ body: String, status: Int = 200, headers: [String: String] = [:]) -> Reply {
            Reply(status: status, headers: headers, chunks: [Data(body.utf8)])
        }

        /// stream 是一条事件流的回答：带上事件流的 `Content-Type`，送完给定的块后按 `ending` 收场。
        public static func stream(_ chunks: [String] = [], status: Int = 200, ending: Ending = .hold) -> Reply {
            Reply(
                status: status, headers: ["Content-Type": "text/event-stream"], chunks: chunks.map { Data($0.utf8) },
                ending: ending)
        }
    }

    /// Received 是网络那头实际收到的一个请求。
    public struct Received: Sendable {
        public let method: String
        public let path: String
        public let headers: [String: String]
        /// body 是请求体的全部字节；上传任务的体是流，这里读完才记下，没有体就是空。
        public let body: Data

        /// header 按不区分大小写取一个请求头。
        public func header(_ name: String) -> String? {
            headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
    }

    /// host 是这个实例专属的主机名；`url(_:)` 拼出的地址才会被截住。
    public let host: String
    private let slot: Slot

    public init() {
        let host = "stub-\(UUID().uuidString.lowercased()).example.test"
        let slot = Slot()
        self.host = host
        self.slot = slot
        slots.withLock { $0[host] = slot }
    }

    deinit {
        let host = host
        slots.withLock { _ = $0.removeValue(forKey: host) }
    }

    /// url 拼出指向这个假网络的地址，`path` 以 `/` 开头。
    public func url(_ path: String) -> URL {
        URL(string: "https://\(host)\(path)")!
    }

    /// configuration 是把请求交给假网络的会话配置；`base` 是在它上面改，默认是临时配置。
    public func configuration(base: URLSessionConfiguration = .ephemeral) -> URLSessionConfiguration {
        base.protocolClasses = [StubURLProtocol.self]
        return base
    }

    /// reply 登记下一个请求的回答；多次登记按先后顺序一个请求用一个。
    public func reply(_ reply: Reply) {
        slot.state.withLock { $0.replies.append(reply) }
    }

    /// end 让一条被 `.hold` 住的连接收场（正常结束或以网络错误断开），没有这样的连接时什么也不做。
    /// 测试靠它在「读的一方已经读走了前面的数据」之后再断，不必猜时序。
    public func end(_ ending: Ending) {
        let live = slot.state.withLock { state in
            let live = state.live
            state.live = nil
            return live
        }
        live?(ending)
    }

    /// received 是收到过的请求，按到达的先后。
    public var received: [Received] { slot.state.withLock { $0.received } }

    /// abandoned 是被读的一方中途放弃的连接数（正常结束或失败的不算）。
    public var abandoned: Int { slot.state.withLock { $0.abandoned } }
}

// MARK: 协议层

private struct SlotState {
    var replies: [StubNetwork.Reply] = []
    var received: [StubNetwork.Received] = []
    var abandoned = 0
    /// live 是当前挂着的那条连接的收场入口。
    var live: (@Sendable (StubNetwork.Ending) -> Void)?
}

private final class Slot: Sendable {
    let state = Mutex(SlotState())
}

/// slots 是主机名到登记簿的对照；系统用类（不是实例）来选协议，所以只能放在全局。
private let slots = Mutex<[String: Slot]>([:])

/// ProtocolBox 把协议实例递给 `end(_:)` 用的闭包。
/// `URLProtocol` 的实例不是 Sendable，但它的 `client` 回调本来就允许从任意线程调用（系统的网络栈自己也是这样用的），
/// 这里只拿它做收场这一件事，别的状态一概不碰。
private struct ProtocolBox: @unchecked Sendable {
    let value: StubURLProtocol
}

private final class StubURLProtocol: URLProtocol {
    /// finished 标记这条连接已经自己收了场；之后系统再调 `stopLoading` 就不算「被放弃」。
    /// 收场可能来自测试线程，`stopLoading` 来自系统线程，所以要加锁。
    private let finished = Mutex(false)

    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        return slots.withLock { $0[host] != nil }
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host, let slot = slots.withLock({ $0[host] }) else {
            complete(.fail(.cannotFindHost))
            return
        }
        let body = Self.bodyBytes(of: request)
        let reply: StubNetwork.Reply? = slot.state.withLock { state in
            state.received.append(
                StubNetwork.Received(
                    method: request.httpMethod ?? "GET", path: url.path, headers: request.allHTTPHeaderFields ?? [:],
                    body: body))
            return state.replies.isEmpty ? nil : state.replies.removeFirst()
        }
        guard let reply else {
            // 没登记回答就是测试漏写了，让它以明显的网络错误失败，而不是挂住。
            complete(.fail(.cannotConnectToHost))
            return
        }

        let response: URLResponse =
            reply.isHTTP
            ? HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
            : URLResponse(url: url, mimeType: "text/plain", expectedContentLength: -1, textEncodingName: nil)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for chunk in reply.chunks { client?.urlProtocol(self, didLoad: chunk) }
        if case .hold = reply.ending {
            let box = ProtocolBox(value: self)
            slot.state.withLock { $0.live = { ending in box.value.complete(ending) } }
        } else {
            complete(reply.ending)
        }
    }

    /// bodyBytes 读出请求体：普通请求在 `httpBody` 里，上传任务（`upload(fromFile:)`）给的是 `httpBodyStream`。
    private static func bodyBytes(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    override func stopLoading() {
        let alreadyFinished = finished.withLock { $0 }
        guard !alreadyFinished, let host = request.url?.host, let slot = slots.withLock({ $0[host] }) else { return }
        slot.state.withLock { $0.abandoned += 1 }
    }

    fileprivate func complete(_ ending: StubNetwork.Ending) {
        switch ending {
        case .finish:
            finished.withLock { $0 = true }
            client?.urlProtocolDidFinishLoading(self)
        case .fail(let code):
            finished.withLock { $0 = true }
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .hold:
            break
        }
    }
}
