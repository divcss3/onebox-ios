import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxCore

private func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

@Suite("URLSessionTransport：一问一答")
struct URLSessionTransportDataTests {
    @Test("原样交出状态码、响应头与响应体")
    func returnsStatusHeadersAndBody() async throws {
        let net = StubNetwork()
        net.reply(
            .text(
                #"{"ok":true}"#, status: 201,
                headers: ["Content-Type": "application/json", "X-Gate-Token-Renewed": "renewed"]))
        let transport = URLSessionTransport(configuration: net.configuration())

        let (data, response) = try await transport.data(for: URLRequest(url: net.url("/api/status")))

        #expect(response.statusCode == 201)
        #expect(response.value(forHTTPHeaderField: "x-gate-token-renewed") == "renewed")
        #expect(text(data) == #"{"ok":true}"#)
    }

    @Test("错误状态码也是一次正常的往返，由上层去解读")
    func anErrorStatusIsStillAResponse() async throws {
        let net = StubNetwork()
        net.reply(.text(#"{"error":"请先登录"}"#, status: 401))
        let transport = URLSessionTransport(configuration: net.configuration())

        let (data, response) = try await transport.data(for: URLRequest(url: net.url("/api/status")))

        #expect(response.statusCode == 401)
        #expect(text(data).contains("请先登录"))
    }

    @Test("方法、路径与调用方写的请求头原样发出")
    func sendsTheRequestAsGiven() async throws {
        let net = StubNetwork()
        net.reply(.text("{}"))
        let transport = URLSessionTransport(configuration: net.configuration())
        var request = URLRequest(url: net.url("/api/items/1"))
        request.httpMethod = "PUT"
        request.setValue("FixtureValue", forHTTPHeaderField: "X-Fixture")

        _ = try await transport.data(for: request)

        let received = try #require(net.received.first)
        #expect(received.method == "PUT")
        #expect(received.path == "/api/items/1")
        #expect(received.header("x-fixture") == "FixtureValue")
    }

    @Test("回答不是 HTTP 响应：按「服务器响应无效」失败")
    func aNonHTTPResponseIsRejected() async {
        let net = StubNetwork()
        net.reply(StubNetwork.Reply(chunks: [Data("x".utf8)], isHTTP: false))
        let transport = URLSessionTransport(configuration: net.configuration())

        await #expect(throws: URLError.self) {
            _ = try await transport.data(for: URLRequest(url: net.url("/api/status")))
        }
    }

    @Test("网络层的失败原样抛出，由上层去翻译")
    func networkFailuresPropagate() async {
        let net = StubNetwork()
        net.reply(StubNetwork.Reply(ending: .fail(.notConnectedToInternet)))
        let transport = URLSessionTransport(configuration: net.configuration())

        do {
            _ = try await transport.data(for: URLRequest(url: net.url("/api/status")))
            Issue.record("本该抛出网络错误")
        } catch {
            #expect((error as? URLError)?.code == .notConnectedToInternet)
        }
    }
}

@Suite("URLSessionTransport：不留痕迹")
struct URLSessionTransportPrivacyTests {
    @Test("不管传进来什么配置，都关掉 Cookie 与缓存")
    func disablesCookiesAndCachingWhateverTheConfiguration() {
        let configuration = URLSessionTransport(configuration: .default).configuration

        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(!configuration.waitsForConnectivity)
    }

    @Test("系统共用的 Cookie 库里有这个主机的 Cookie，请求也不带它")
    func doesNotSendCookiesFromTheSharedStore() async throws {
        let net = StubNetwork()
        let cookie = try #require(
            HTTPCookie(properties: [
                .domain: net.host, .path: "/", .name: "sid", .value: "FixtureCookie_0000000001", .secure: "TRUE",
            ]))
        HTTPCookieStorage.shared.setCookie(cookie)
        defer { HTTPCookieStorage.shared.deleteCookie(cookie) }
        net.reply(.text("{}"))
        // 故意用共享 Cookie 库的默认配置：传输层得自己把它关掉。
        let transport = URLSessionTransport(configuration: net.configuration(base: .default))

        _ = try await transport.data(for: URLRequest(url: net.url("/api/status")))

        #expect(net.received.first?.header("Cookie") == nil)
    }

    @Test("服务器要种 Cookie 也不收")
    func ignoresSetCookie() async throws {
        let net = StubNetwork()
        net.reply(.text("{}", headers: ["Set-Cookie": "sid=FixtureCookie_0000000001; Path=/; Secure"]))
        net.reply(.text("{}"))
        let transport = URLSessionTransport(configuration: net.configuration(base: .default))

        _ = try await transport.data(for: URLRequest(url: net.url("/api/status")))
        _ = try await transport.data(for: URLRequest(url: net.url("/api/status")))

        #expect(net.received.count == 2)
        #expect(net.received.last?.header("Cookie") == nil)
        #expect(HTTPCookieStorage.shared.cookies(for: net.url("/api/status"))?.isEmpty ?? true)
    }
}

@Suite("URLSessionTransport：事件流")
struct URLSessionTransportStreamTests {
    private func open(_ net: StubNetwork) async throws -> HTTPStreamResponse {
        try await URLSessionTransport(configuration: net.configuration())
            .stream(for: URLRequest(url: net.url("/api/events")))
    }

    /// collect 读完一条流，返回读到的每一块与结束时的错误；读到的块同时记进 `received`，方便别的任务边读边看。
    private func collect(
        _ head: HTTPStreamResponse, into received: Collector<String> = Collector()
    ) async -> (chunks: [String], failure: (any Error)?) {
        do {
            for try await chunk in head.chunks { received.append(text(chunk)) }
            return (received.values, nil)
        } catch {
            return (received.values, error)
        }
    }

    @Test("响应头先到；数据按行一块块交出，合起来与服务器发的一致")
    func deliversLineByLine() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n\ndata: 2\n\n"], ending: .finish))

        let head = try await open(net)
        let result = await collect(head)

        #expect(head.response.statusCode == 200)
        #expect(head.response.value(forHTTPHeaderField: "Content-Type") == "text/event-stream")
        #expect(result.chunks == ["data: 1\n", "\n", "data: 2\n", "\n"])
        #expect(result.failure == nil)
    }

    @Test("不是事件流的响应按网络块原样交出：含换行也不按行切")
    func binaryResponsesAreNotSplitByLines() async throws {
        let net = StubNetwork()
        let payload = Data((0..<400).map { UInt8($0 % 10 == 0 ? 0x0A : 0x41) })
        net.reply(StubNetwork.Reply(headers: ["Content-Type": "video/mp4"], chunks: [payload]))

        let head = try await open(net)
        var received = Data()
        var chunkCount = 0
        for try await chunk in head.chunks {
            received.append(chunk)
            chunkCount += 1
        }

        #expect(received == payload)
        #expect(chunkCount <= 3)
    }

    @Test("没有换行的尾巴在连接结束时也交出去")
    func flushesATrailingFragmentAtTheEnd() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n\ntail"], ending: .finish))

        let result = await collect(try await open(net))

        #expect(result.chunks == ["data: 1\n", "\n", "tail"])
    }

    @Test("很长的一行也不会憋住：满 4096 字节就交出一块")
    func flushesVeryLongLinesInBlocks() async throws {
        let net = StubNetwork()
        net.reply(.stream([String(repeating: "a", count: 10_000)], ending: .finish))

        let result = await collect(try await open(net))

        #expect(result.chunks.map(\.utf8.count) == [4096, 4096, 1808])
    }

    @Test("多字节字符被拆在两次到达之间也不要紧：合起来仍是原文")
    func keepsMultiByteCharactersIntactAcrossArrivals() async throws {
        let net = StubNetwork()
        let bytes = Array("data: 你好\n\n".utf8)
        net.reply(
            StubNetwork.Reply(
                headers: ["Content-Type": "text/event-stream"], chunks: [Data(bytes[0..<7]), Data(bytes[7...])]))

        let result = await collect(try await open(net))

        #expect(result.chunks.joined() == "data: 你好\n\n")
    }

    @Test("错误状态码照样交出响应与响应体，由上层读出错误")
    func deliversAnErrorBodyToo() async throws {
        let net = StubNetwork()
        net.reply(.text(#"{"error":"请先登录"}"#, status: 401, headers: ["Content-Type": "application/json"]))

        let head = try await open(net)
        let result = await collect(head)

        #expect(head.response.statusCode == 401)
        #expect(result.chunks.joined() == #"{"error":"请先登录"}"#)
    }

    @Test("服务器收了场：已经读到的照给，然后正常结束")
    func endsNormallyWhenTheServerClosesTheConnection() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n"]))
        let head = try await open(net)
        let received = Collector<String>()
        let reader = Task { await collect(head, into: received) }

        #expect(await eventually { received.count == 1 })
        net.end(.finish)
        let result = await reader.value

        #expect(result.chunks == ["data: 1\n"])
        #expect(result.failure == nil)
    }

    @Test("读到一半断了：已经读到的照给，然后以错误结束")
    func failsAfterDeliveringWhatArrived() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n"]))
        let head = try await open(net)
        let received = Collector<String>()
        let reader = Task { await collect(head, into: received) }

        #expect(await eventually { received.count == 1 })
        net.end(.fail(.networkConnectionLost))
        let result = await reader.value

        #expect(result.chunks == ["data: 1\n"])
        #expect((result.failure as? URLError)?.code == .networkConnectionLost)
    }

    @Test("回答不是 HTTP 响应：按「服务器响应无效」失败")
    func aNonHTTPResponseIsRejected() async {
        let net = StubNetwork()
        net.reply(StubNetwork.Reply(isHTTP: false))

        await #expect(throws: URLError.self) { _ = try await open(net) }
    }

    @Test("读的一方取消任务：连接被真正放弃")
    func abandonsTheConnectionWhenTheReaderIsCancelled() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n"]))
        let head = try await open(net)
        let received = Collector<String>()
        let reader = Task { await collect(head, into: received) }

        #expect(await eventually { received.count == 1 })
        reader.cancel()
        _ = await reader.value

        #expect(await eventually { net.abandoned == 1 })
    }

    /// readOneChunkAndLeave 读一块就走：函数返回时那条流随之释放，和真正的调用方一样。
    private func readOneChunkAndLeave(_ net: StubNetwork) async throws {
        let head = try await open(net)
        for try await _ in head.chunks { break }
    }

    @Test("读的一方跳出循环不再读：连接同样被放弃")
    func abandonsTheConnectionWhenTheReaderStopsReading() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n"]))

        try await readOneChunkAndLeave(net)

        #expect(await eventually { net.abandoned == 1 })
    }

    @Test("正常结束的连接不算被放弃")
    func aFinishedConnectionIsNotAbandoned() async throws {
        let net = StubNetwork()
        net.reply(.stream(["data: 1\n"], ending: .finish))

        _ = await collect(try await open(net))
        try await Task.sleep(for: .milliseconds(50))

        #expect(net.abandoned == 0)
    }
}
