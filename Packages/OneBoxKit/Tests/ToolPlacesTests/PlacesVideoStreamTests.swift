import Foundation
import OneBoxCore
import OneBoxTestSupport
import Synchronization
import Testing

@testable import ToolPlaces

private let videoGateToken = "4102444800." + String(repeating: "0", count: 64)
private let videoSessionToken = "FixtureSession_0000000001"

/// 边下边播：加载器把播放器要的分段换成带凭据的 Range 请求，用真的 AVFoundation 放夹具里的样例 MP4。
@MainActor
struct PlacesVideoStreamTests {
    private func video() throws -> MediaItem {
        try #require(Fixed.library().item(id: "103"))
    }

    @Test("Range 头按起点与长度拼；长度为零或要整段到尾时不写终点")
    func rangeHeader() {
        #expect(PlacesVideoStream.rangeHeader(offset: 0, length: 2, toEnd: false) == "bytes=0-1")
        #expect(PlacesVideoStream.rangeHeader(offset: 1024, length: 2048, toEnd: false) == "bytes=1024-3071")
        #expect(PlacesVideoStream.rangeHeader(offset: 1024, length: 2048, toEnd: true) == "bytes=1024-")
        #expect(PlacesVideoStream.rangeHeader(offset: 0, length: 0, toEnd: false) == "bytes=0-")
    }

    @Test("总长：Content-Range 斜杠后的数；只有整段 200 才看 Content-Length，206 的不算")
    func totalLength() {
        #expect(
            PlacesVideoStream.totalLength(
                contentRange: "bytes 0-1023/5678", statusCode: 206, contentLength: "1024") == 5678)
        #expect(PlacesVideoStream.totalLength(contentRange: nil, statusCode: 200, contentLength: "5678") == 5678)
        #expect(PlacesVideoStream.totalLength(contentRange: nil, statusCode: 206, contentLength: "1024") == nil)
        #expect(
            PlacesVideoStream.totalLength(contentRange: "bytes 0-1023/*", statusCode: 206, contentLength: "1024")
                == nil)
    }

    @Test("内容类型：视频按响应头认；不是视频类型（夹具的 JSON）也按 MP4 报")
    func contentType() {
        #expect(PlacesVideoStream.contentType(mime: "video/mp4") == "public.mpeg-4")
        #expect(PlacesVideoStream.contentType(mime: "video/mp4; charset=binary") == "public.mpeg-4")
        #expect(PlacesVideoStream.contentType(mime: "application/json") == "public.mpeg-4")
        #expect(PlacesVideoStream.contentType(mime: nil) == "public.mpeg-4")
    }

    @Test("边下边播：带两枚令牌与 Range 分段取样例 MP4，读到长度就能播")
    func streamsTheVideoWithAuthAndRanges() async throws {
        let transport = RangeVideoTransport(bytes: try Fixture.data("places/sample-video.mp4"))
        let credentials = StubCredentials(gateToken: videoGateToken, sessionToken: videoSessionToken)
        let client = APIClient(
            baseURL: URL(string: "https://box.example.test")!, transport: transport, credentials: credentials,
            log: NoRequestLog())
        let item = try video()
        let stream = PlacesVideoStream(client: client, item: item)
        let player = PlacesPlayerModel(asset: stream.makeAsset(), stream: stream, startAt: 0, autoplay: true)

        #expect(await eventually(timeout: .seconds(10)) { player.ready }, "等加载器读到长度")
        #expect(abs(player.length - 12) < 0.2)
        #expect(player.failure.isEmpty)
        #expect(await eventually(timeout: .seconds(10)) { player.current > 0.2 }, "从分段流的 MP4 能播起来")
        #expect(
            await eventually(timeout: .seconds(10)) { player.buffered.contains { $0.upperBound > 11 } },
            "系统播放器对分段流的视频也报出已缓冲的时间段")

        let sent = transport.sent
        #expect(!sent.isEmpty)
        #expect(sent.allSatisfy { $0.path == "/api/places/media/103/file" })
        #expect(sent.allSatisfy { $0.query == "v=1" })
        #expect(sent.allSatisfy { $0.header("X-Gate-Token") == videoGateToken })
        #expect(sent.allSatisfy { $0.header("Authorization") == "Bearer \(videoSessionToken)" })
        #expect(sent.allSatisfy { $0.header("Range")?.hasPrefix("bytes=") == true })
        #expect(sent.contains { $0.header("Range")?.hasPrefix("bytes=0-") == true })
        player.pause()
    }

    @Test("服务器回 404：服务器的原话成为播放器的失败原因")
    func failureMessageComesFromTheServer() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/media/103/file", .apiFailure(status: 404, message: "这段视频不存在"))
        let item = try video()
        let stream = PlacesVideoStream(client: h.api, item: item)
        let player = PlacesPlayerModel(asset: stream.makeAsset(), stream: stream, autoplay: false)

        #expect(await eventually { !player.failure.isEmpty }, "等加载器读到服务器的 404")
        #expect(player.failure == "这段视频不存在")
        #expect(!player.ready)
        #expect(stream.failureMessage == "这段视频不存在")
    }
}

/// RangeVideoTransport 是测试用的分段视频服务器：按请求里的 Range 从夹具里的样例 MP4 切一段回 206，并记下每个请求。
/// 视频只有十几 KB，切成 1 KB 的小块送出，模拟边下边播。
private final class RangeVideoTransport: HTTPTransport, @unchecked Sendable {
    struct Sent: Sendable {
        let path: String
        let query: String?
        let headers: [String: String]

        func header(_ name: String) -> String? {
            headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
    }

    private let bytes: Data
    private let state = Mutex<[Sent]>([])

    init(bytes: Data) {
        self.bytes = bytes
    }

    var sent: [Sent] { state.withLock { $0 } }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        record(request)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "video/mp4", "Content-Length": String(bytes.count), "Accept-Ranges": "bytes",
            ])!
        return (bytes, response)
    }

    func stream(for request: URLRequest) async throws -> HTTPStreamResponse {
        record(request)
        let total = bytes.count
        let range = Self.range(of: request, total: total)
        let slice: Data
        let status: Int
        var headers = ["Content-Type": "video/mp4", "Accept-Ranges": "bytes"]
        if let range {
            status = 206
            slice = bytes.subdata(in: range)
            headers["Content-Range"] = "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(total)"
        } else {
            status = 200
            slice = bytes
        }
        headers["Content-Length"] = String(slice.count)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        let chunks = AsyncThrowingStream<Data, any Error> { continuation in
            var start = 0
            while start < slice.count {
                let end = min(start + 1024, slice.count)
                continuation.yield(slice.subdata(in: start..<end))
                start = end
            }
            continuation.finish()
        }
        return HTTPStreamResponse(response: response, chunks: chunks)
    }

    private func record(_ request: URLRequest) {
        let url = request.url
        let components = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        let sent = Sent(
            path: components?.percentEncodedPath ?? url?.path ?? "",
            query: components?.percentEncodedQuery,
            headers: request.allHTTPHeaderFields ?? [:])
        state.withLock { $0.append(sent) }
    }

    private static func range(of request: URLRequest, total: Int) -> Range<Int>? {
        guard let header = request.value(forHTTPHeaderField: "Range"), header.hasPrefix("bytes=") else { return nil }
        let spec = String(header.dropFirst("bytes=".count))
        let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let start = Int(parts[0]) else { return nil }
        let requestedEnd = parts[1].isEmpty ? total - 1 : (Int(parts[1]) ?? total - 1)
        let end = min(requestedEnd, total - 1)
        guard start >= 0, start <= end else { return nil }
        return start..<(end + 1)
    }
}
