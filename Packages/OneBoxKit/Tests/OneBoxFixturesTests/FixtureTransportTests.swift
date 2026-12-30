import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxFixtures

@Suite("FixtureTransport：作为 HTTPTransport 回放")
struct FixtureTransportTests {
    private func makeTransport(
        _ routes: String, files: [String: String], scenario: String? = nil,
        clock: any Clock<Duration> = ContinuousClock()
    ) throws -> (FixtureTransport, FixtureDirectory) {
        var all = files
        all["routes.json"] = #"{"routes":[\#(routes)]}"#
        let directory = try FixtureDirectory.make(all)
        let router = try FixtureRouter(root: directory.url, scenario: scenario)
        return (FixtureTransport(router: router, clock: clock), directory)
    }

    private func request(_ method: String, _ path: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://box.example.test\(path)")!)
        request.httpMethod = method
        return request
    }

    @Test("data：回文件内容与状态码，路径只看 URL 的路径部分（查询串不参与）")
    func dataRepliesWithTheFile() async throws {
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/a","file":"a.json","status":201}"#, files: ["a.json": "BODY"])
        defer { directory.remove() }

        let (data, response) = try await transport.data(for: request("GET", "/api/a?x=1"))

        #expect(String(decoding: data, as: UTF8.self) == "BODY")
        #expect(response.statusCode == 201)
    }

    @Test("经 APIClient 走一遍：信封被拆开，没有路由的请求变成「接口不存在」")
    func worksUnderAnAPIClient() async throws {
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/a","file":"a.json"}"#,
            files: ["a.json": #"{"code":0,"message":"ok","data":{"n":7}}"#])
        defer { directory.remove() }
        let api = APIClient(
            baseURL: URL(string: "https://box.example.test")!, transport: transport, credentials: StubCredentials(),
            log: NoRequestLog())

        let value: Counter = try await api.get("/a")
        let error = await #expect(throws: ApiError.self) { let _: Counter = try await api.get("/missing") }

        #expect(value.n == 7)
        #expect(error?.status == 404)
        #expect(error?.message == "接口不存在")
    }

    @Test("请求头与请求体原样交给路由表：登录与否由头决定，敲门对不对由体决定")
    func transportPassesHeadersAndBodyToTheRoutes() async throws {
        let (transport, directory) = try makeTransport(
            """
            {"method":"POST","path":"/api/x","when":{"header":{"Authorization":"Bearer A"},"body_contains":"yes"},"file":"hit.json"},
            {"method":"POST","path":"/api/x","file":"miss.json"}
            """,
            files: ["hit.json": "HIT", "miss.json": "MISS"])
        defer { directory.remove() }

        var matching = request("POST", "/api/x")
        matching.setValue("Bearer A", forHTTPHeaderField: "Authorization")
        matching.httpBody = Data("yes".utf8)
        var headerOnly = request("POST", "/api/x")
        headerOnly.setValue("Bearer A", forHTTPHeaderField: "Authorization")

        let (hit, _) = try await transport.data(for: matching)
        let (miss, _) = try await transport.data(for: headerOnly)
        let streamed = try await transport.stream(for: matching)
        var chunks = streamed.chunks.makeAsyncIterator()

        #expect(String(decoding: hit, as: UTF8.self) == "HIT")
        #expect(String(decoding: miss, as: UTF8.self) == "MISS")
        #expect(String(decoding: try #require(try await chunks.next()), as: UTF8.self) == "HIT")
    }

    @Test("Range：成功响应带 Range 头就切一段回 206，带 Content-Range 与长度；不带头回整段并说明支持分段")
    func servesByteRanges() async throws {
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/v.mp4","file":"v.mp4"}"#, files: ["v.mp4": "0123456789"])
        defer { directory.remove() }

        var partial = request("GET", "/api/v.mp4")
        partial.setValue("bytes=2-5", forHTTPHeaderField: "Range")
        let head = try await transport.stream(for: partial)
        var body = Data()
        for try await chunk in head.chunks { body.append(chunk) }

        #expect(head.response.statusCode == 206)
        #expect(head.response.value(forHTTPHeaderField: "Content-Type") == "video/mp4")
        #expect(head.response.value(forHTTPHeaderField: "Content-Range") == "bytes 2-5/10")
        #expect(head.response.value(forHTTPHeaderField: "Accept-Ranges") == "bytes")
        #expect(String(decoding: body, as: UTF8.self) == "2345")

        let (data, response) = try await transport.data(for: request("GET", "/api/v.mp4"))
        #expect(response.statusCode == 200)
        #expect(response.value(forHTTPHeaderField: "Accept-Ranges") == "bytes")
        #expect(String(decoding: data, as: UTF8.self) == "0123456789")
    }

    @Test("failure 路由让请求抛出对应的传输错误")
    func failureThrows() async throws {
        let (transport, directory) = try makeTransport(
            #"{"method":"*","path":"/*","failure":"timeout"}"#, files: [:])
        defer { directory.remove() }

        let error = await #expect(throws: URLError.self) { try await transport.data(for: request("GET", "/api/a")) }

        #expect(error?.code == .timedOut)
    }

    @Test("延迟走注入的时钟：时钟没走，响应就不回；走到了才回")
    func delayUsesTheClock() async throws {
        let clock = ManualClock()
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/a","file":"a.json","delay_ms":300}"#, files: ["a.json": "BODY"], clock: clock
        )
        defer { directory.remove() }
        let done = CallCounter()

        let task = Task {
            _ = try await transport.data(for: request("GET", "/api/a"))
            done.increment()
        }
        #expect(await clock.waitForSleepers())
        #expect(done.count == 0)
        await clock.advance(by: .milliseconds(300))
        try await task.value

        #expect(done.count == 1)
    }

    @Test("stream：帧依次送出，送完不收尾，连接一直开着")
    func streamDeliversFramesThenStaysOpen() async throws {
        let clock = ManualClock()
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/s","file":"s.sse"}"#,
            files: ["s.sse": "data: 1\n\ndata: 2\n\n"], clock: clock)
        defer { directory.remove() }

        let head = try await transport.stream(for: request("GET", "/api/s"))
        var iterator = head.chunks.makeAsyncIterator()

        #expect(head.response.statusCode == 200)
        #expect(String(decoding: try #require(try await iterator.next()), as: UTF8.self) == "data: 1\n\n")
        #expect(String(decoding: try #require(try await iterator.next()), as: UTF8.self) == "data: 2\n\n")
        #expect(await clock.waitForSleepers())
    }

    @Test("帧送完之后每隔一个心跳间隔补一个心跳，像真服务器一样让客户端知道连接还活着")
    func streamSendsHeartbeats() async throws {
        let clock = ManualClock()
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/s","file":"s.sse"}"#, files: ["s.sse": "data: 1\n\n"], clock: clock)
        defer { directory.remove() }

        let head = try await transport.stream(for: request("GET", "/api/s"))
        var iterator = head.chunks.makeAsyncIterator()
        _ = try await iterator.next()
        #expect(await clock.waitForSleepers())
        await clock.advance(by: FixtureTransport.heartbeatInterval)

        #expect(String(decoding: try #require(try await iterator.next()), as: UTF8.self) == ": ping\n\n")
    }

    @Test("读的一方放手后，事件流的后台任务也收场：不留下永远睡着的任务")
    func abandonedStreamsStopTheirTask() async throws {
        let clock = ManualClock()
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/s","file":"s.sse"}"#, files: ["s.sse": "data: 1\n\n"], clock: clock)
        defer { directory.remove() }

        do {
            let head = try await transport.stream(for: request("GET", "/api/s"))
            var iterator = head.chunks.makeAsyncIterator()
            _ = try await iterator.next()
            #expect(await clock.waitForSleepers())
        }

        #expect(await eventually({ clock.sleeperCount == 0 }))
    }

    @Test("对一次性响应的路由调 stream，得到一整块内容后收尾")
    func streamOfAPlainBody() async throws {
        let (transport, directory) = try makeTransport(
            #"{"method":"GET","path":"/api/a","file":"a.json"}"#, files: ["a.json": "BODY"])
        defer { directory.remove() }

        let head = try await transport.stream(for: request("GET", "/api/a"))
        // 读放进任务、等待设上限：一次性响应若被误当成事件流，会一直等心跳，这条要变红而不是挂住。
        let log = ChunkLog()
        let reader = Task {
            do {
                for try await chunk in head.chunks { await log.add(String(decoding: chunk, as: UTF8.self)) }
            } catch {}
            await log.finish()
        }

        #expect(await eventually { await log.finished })
        await settle(reader)
        #expect(await log.chunks == ["BODY"])
    }
}

private actor ChunkLog {
    private(set) var chunks: [String] = []
    private(set) var finished = false

    func add(_ chunk: String) { chunks.append(chunk) }
    func finish() { finished = true }
}

private struct Counter: Decodable, Sendable {
    let n: Int
}
