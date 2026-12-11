import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxCore

private func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

private func writeTemp(_ data: Data) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID().uuidString).bin")
    try data.write(to: url)
    return url
}

@Suite("URLSessionTransport：文件上传")
struct URLSessionTransportUploadTests {
    @Test("请求体就是文件的原样字节；方法、路径与调用方写的头不变；响应原样交回")
    func sendsTheFileAsTheBody() async throws {
        let net = StubNetwork()
        net.reply(.text(#"{"ok":true}"#, status: 201, headers: ["Content-Type": "application/json"]))
        let transport = URLSessionTransport(configuration: net.configuration())
        let content = Data((0..<100_000).map { UInt8(truncatingIfNeeded: ($0 * 13) % 241) })
        let file = try writeTemp(content)
        defer { try? FileManager.default.removeItem(at: file) }
        var request = URLRequest(url: net.url("/api/files"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=B", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await transport.upload(for: request, fromFile: file, progress: nil)

        #expect(response.statusCode == 201)
        #expect(text(data) == #"{"ok":true}"#)
        let received = try #require(net.received.first)
        #expect(received.method == "POST")
        #expect(received.path == "/api/files")
        #expect(received.header("Content-Type") == "multipart/form-data; boundary=B")
        #expect(received.body == content)
    }

    @Test("错误状态码也是一次正常的往返，由上层去解读")
    func anErrorStatusIsStillAResponse() async throws {
        let net = StubNetwork()
        net.reply(.text(#"{"error":"文件太大了"}"#, status: 413))
        let transport = URLSessionTransport(configuration: net.configuration())
        let file = try writeTemp(Data("x".utf8))
        defer { try? FileManager.default.removeItem(at: file) }
        var request = URLRequest(url: net.url("/api/files"))
        request.httpMethod = "POST"

        let (data, response) = try await transport.upload(for: request, fromFile: file, progress: nil)

        #expect(response.statusCode == 413)
        #expect(text(data).contains("文件太大了"))
    }

    @Test("网络层的失败原样抛出，由上层去翻译")
    func networkFailuresPropagate() async throws {
        let net = StubNetwork()
        net.reply(StubNetwork.Reply(ending: .fail(.notConnectedToInternet)))
        let transport = URLSessionTransport(configuration: net.configuration())
        let file = try writeTemp(Data("x".utf8))
        defer { try? FileManager.default.removeItem(at: file) }
        var request = URLRequest(url: net.url("/api/files"))
        request.httpMethod = "POST"

        do {
            _ = try await transport.upload(for: request, fromFile: file, progress: nil)
            Issue.record("本该抛出网络错误")
        } catch {
            #expect((error as? URLError)?.code == .notConnectedToInternet)
        }
    }

    @Test("回答不是 HTTP 响应：按「服务器响应无效」失败")
    func aNonHTTPResponseIsRejected() async throws {
        let net = StubNetwork()
        net.reply(StubNetwork.Reply(chunks: [Data("x".utf8)], isHTTP: false))
        let transport = URLSessionTransport(configuration: net.configuration())
        let file = try writeTemp(Data("x".utf8))
        defer { try? FileManager.default.removeItem(at: file) }
        var request = URLRequest(url: net.url("/api/files"))
        request.httpMethod = "POST"

        await #expect(throws: URLError.self) {
            _ = try await transport.upload(for: request, fromFile: file, progress: nil)
        }
    }
}

@Suite("UploadProgressHandler：进度换算")
struct UploadProgressHandlerTests {
    private func someTask() -> URLSessionTask {
        URLSession(configuration: .ephemeral).dataTask(with: URL(string: "https://box.example.test/x")!)
    }

    @Test("已发字节占总字节的比例，随发送推进", arguments: [(0, 0.0), (25, 0.25), (100, 1.0)])
    func reportsTheFractionSent(sent: Int64, fraction: Double) {
        let seen = Collector<Double>()
        let handler = UploadProgressHandler(onProgress: { seen.append($0) })

        handler.urlSession(
            URLSession.shared, task: someTask(), didSendBodyData: 1, totalBytesSent: sent, totalBytesExpectedToSend: 100
        )

        #expect(seen.values == [fraction])
    }

    @Test("总量未知（系统给负数）或为 0 时不报进度，也不除零")
    func staysSilentWhenTheTotalIsUnknown() {
        let seen = Collector<Double>()
        let handler = UploadProgressHandler(onProgress: { seen.append($0) })

        handler.urlSession(
            URLSession.shared, task: someTask(), didSendBodyData: 1, totalBytesSent: 10,
            totalBytesExpectedToSend: NSURLSessionTransferSizeUnknown)
        handler.urlSession(
            URLSession.shared, task: someTask(), didSendBodyData: 0, totalBytesSent: 0, totalBytesExpectedToSend: 0)

        #expect(seen.values.isEmpty)
    }
}
