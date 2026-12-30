import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxCore

@Suite("APIClient：分段流式下载")
struct APIClientStreamTests {
    @Test("带凭据与额外请求头发 GET，响应头与分段内容原样交回；门禁令牌续期照样存下")
    func streamsWithCredentialsAndExtraHeaders() async throws {
        let h = APIHarness(gateToken: "gate-fixture", sessionToken: "session-fixture")
        let body = Data([0, 1, 2, 3, 4, 5, 6, 7])
        h.transport.stub(
            "GET", "/api/places/media/103/file",
            .bytes(
                body, status: 206, contentType: "video/mp4",
                headers: [
                    "Content-Range": "bytes 0-7/99", "Accept-Ranges": "bytes",
                    "X-Gate-Token-Renewed": "gate-renewed",
                ]))

        let head = try await h.api.streamDownload(
            "/places/media/103/file", query: [URLQueryItem(name: "v", value: "1")],
            headers: ["Range": "bytes=0-7"], options: RequestOptions(timeout: .seconds(300)))

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/places/media/103/file")
        #expect(sent.query == "v=1")
        #expect(sent.header("X-Gate-Token") == "gate-fixture")
        #expect(sent.header("Authorization") == "Bearer session-fixture")
        #expect(sent.header("Range") == "bytes=0-7")
        #expect(sent.urlRequest.timeoutInterval == 300)
        #expect(head.response.statusCode == 206)
        #expect(head.response.value(forHTTPHeaderField: "Content-Range") == "bytes 0-7/99")
        #expect(h.credentials.renewedGateTokens == ["gate-renewed"])
        var received = Data()
        for try await chunk in head.chunks { received.append(chunk) }
        #expect(received == body)
    }

    @Test("服务器的失败信封照常抛出：状态码与原话；401「请先登录」惊动未授权处理器")
    func failedStatusThrowsTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/media/103/file", .apiFailure(status: 401, message: "请先登录"))

        do {
            _ = try await h.api.streamDownload("/places/media/103/file")
            Issue.record("本该抛出服务器的错误")
        } catch {
            #expect((error as? ApiError)?.status == 401)
            #expect(describeError(error) == "请先登录")
        }
        #expect(h.unauthorized.count == 1)
    }

    @Test("响应头迟迟不来按超时放弃")
    func timesOutWaitingForHeaders() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/media/103/file", .hang)
        let call = Task { () -> String in
            do {
                _ = try await h.api.streamDownload(
                    "/places/media/103/file", options: RequestOptions(timeout: .seconds(5)))
                return "returned"
            } catch {
                return describeError(error)
            }
        }
        #expect(await h.clock.waitForSleepers())
        await h.clock.advance(by: .seconds(5))
        #expect(await call.value == "请求超时，请稍后重试")
    }
}
