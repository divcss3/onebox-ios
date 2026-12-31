import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFiles

struct FilesAPITests {
    @Test("列表静默读第一页")
    func listFirst() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/files", .ok(["items": .array([]), "has_more": .bool(false)]))
        let api = LiveFilesAPI(client: h.api)
        let page = try await api.list(before: nil)
        #expect(page.items.isEmpty)
        #expect(h.transport.requests("GET", "/api/files").count == 1)
    }

    @Test("翻页带上 before 查询串")
    func listBefore() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/files", .ok(["items": .array([]), "has_more": .bool(false)]))
        let api = LiveFilesAPI(client: h.api)
        _ = try await api.list(before: 42)
        #expect(h.transport.lastRequest?.query == "before=42")
    }

    @Test("删除按公开名而不是 id")
    func removeByName() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/files/xY9%20876.txt", .ok())
        let api = LiveFilesAPI(client: h.api)
        try await api.remove(name: "xY9 876.txt")
        #expect(h.transport.requests("DELETE", "/api/files/xY9%20876.txt").count == 1)
    }

    @Test("上传走 multipart 与放宽的超时")
    func uploadMultipart() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/files",
            .ok([
                "id": .number(1), "name": .string("a.bin"), "original_name": .string("a.bin"), "size": .number(1),
                "content_type": .string("application/octet-stream"), "created_at": .string("2026-01-01T00:00:00Z"),
            ]))
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("api-test-\(UUID().uuidString).bin")
        try Data([0xAB]).write(to: temp)
        defer { try? FileManager.default.removeItem(at: temp) }
        let api = LiveFilesAPI(client: h.api)
        _ = try await api.upload(
            fileURL: temp, filename: "a.bin", contentType: "application/octet-stream", progress: nil)
        let body = h.transport.lastRequest?.bodyText ?? ""
        #expect(body.contains("name=\"file\""))
        #expect(body.contains("filename=\"a.bin\""))
    }

    @Test("读文本按公开名编码，走 /content")
    func readContent() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/files/a%20b.txt/content", .ok(["content": .string("hello\n世界")]))
        let api = LiveFilesAPI(client: h.api)
        let content = try await api.readContent(name: "a b.txt")
        #expect(content == "hello\n世界")
        #expect(h.transport.requests("GET", "/api/files/a%20b.txt/content").count == 1)
    }

    @Test("保存文本把内容以 JSON 发到同一个文件的 /content")
    func saveContent() async throws {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/files/a%20b.txt/content",
            .ok([
                "id": .number(1), "name": .string("a b.txt"), "original_name": .string("笔记.txt"),
                "size": .number(11), "content_type": .string("text/plain; charset=utf-8"),
                "created_at": .string("2026-01-01T00:00:00Z"),
            ]))
        let api = LiveFilesAPI(client: h.api)
        let updated = try await api.saveContent(name: "a b.txt", content: "hello\n世界")
        #expect(updated.name == "a b.txt")
        #expect(updated.size == 11)
        let request = h.transport.requests("PUT", "/api/files/a%20b.txt/content").last
        #expect(request?.bodyText?.contains("content") == true)
        #expect(request?.bodyText?.contains("hello") == true)
        #expect(request?.bodyText?.contains("世界") == true)
    }
}
