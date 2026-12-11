import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxCore

private let fakeGateToken = "4102444800." + String(repeating: "0", count: 64)
private let fakeSessionToken = "FixtureSession_0000000001"
private let formType = "multipart/form-data; boundary=TestBoundary"

@Suite("APIClient：postUpload")
struct APIClientUploadTests {
    private func bodyFile(_ text: String = "payload") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID().uuidString).multipart")
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test("POST 请求体文件：类型头是表单自带的那一个，带两枚令牌，信封里的 data 被解出来")
    func postsTheBodyFile() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("POST", "/api/files", .ok(["id": .number(7), "display_name": .string("a")]))
        let file = try bodyFile("hello")
        defer { try? FileManager.default.removeItem(at: file) }

        let item: Item = try await h.api.postUpload("/files", bodyFile: file, contentType: formType)

        #expect(item == Item(id: 7, displayName: "a"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/files")
        #expect(sent.header("Content-Type") == formType)
        #expect(sent.header("Accept") == "application/json")
        #expect(sent.header("X-Gate-Token") == fakeGateToken)
        #expect(sent.header("Authorization") == "Bearer \(fakeSessionToken)")
        #expect(sent.bodyText == "hello")
    }

    @Test("传输层报告的进度原样交到调用方手里")
    func forwardsProgress() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .ok(["id": .number(1), "display_name": .string("a")]))
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let progress = Collector<Double>()

        let _: Item = try await h.api.postUpload(
            "/files", bodyFile: file, contentType: formType, progress: { progress.append($0) })

        #expect(progress.values == [1.0])
    }

    @Test("失败的信封：服务器的话原样成为 ApiError，不是 401 就不惊动未授权处理器")
    func failureEnvelopeBecomesAnApiError() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .apiFailure(status: 413, message: "文件太大了"))
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }

        let error = await failureOf {
            try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty
        }

        #expect(error.status == 413)
        #expect(error.message == "文件太大了")
        #expect(h.unauthorized.count == 0)
    }

    @Test("401「请先登录」与别的接口一样交给未授权处理器一次")
    func aGateRefusalReachesTheUnauthorizedHandler() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .apiFailure(status: 401, message: "请先登录"))
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }

        let error = await failureOf {
            try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty
        }

        #expect(error.status == 401)
        #expect(h.unauthorized.count == 1)
    }

    @Test("断网：翻成统一的网络失败文案")
    func aNetworkFailureIsTranslated() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .failure(URLError(.notConnectedToInternet)))
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }

        let error = await failureOf {
            try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty
        }

        #expect(error.status == 0)
        #expect(error.message == "网络连接失败，请检查网络后重试")
    }

    @Test("默认用上传的时限：比普通请求长，到了上传时限才报请求超时")
    func usesTheUploadTimeLimitByDefault() async throws {
        #expect(Timeouts.upload > Timeouts.request)
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .hang)
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let outcome = Collector<ApiError>()
        let call = Task {
            outcome.append(
                await failureOf { try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty }
            )
        }
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: Timeouts.upload - .seconds(1))
        #expect(outcome.count == 0)
        await h.clock.advance(by: .seconds(2))

        #expect(await eventually { outcome.count == 1 })
        #expect(outcome.values.first?.message == "请求超时，请稍后重试")
        await settle(call)
    }

    @Test("调用方取消：抛出 CancellationError，既不是失败也不触发处理器，也不遗留计时器")
    func cancellationIsNotAFailure() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .hang)
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let call = Task { try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty }
        #expect(await eventually { h.transport.sent.count == 1 })

        call.cancel()

        let outcome = await call.result
        #expect(throws: CancellationError.self) { _ = try outcome.get() }
        #expect(h.unauthorized.count == 0)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("事先就被取消的上传，请求根本不发出")
    func aCancelledUploadIsNeverSent() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .ok())
        let file = try bodyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let call = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await h.api.postUpload("/files", bodyFile: file, contentType: formType) as Empty
        }
        call.cancel()

        let outcome = await call.result

        #expect(throws: CancellationError.self) { _ = try outcome.get() }
        #expect(h.transport.sent.isEmpty)
    }
}
