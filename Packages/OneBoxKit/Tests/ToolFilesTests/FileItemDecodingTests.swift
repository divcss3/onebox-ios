import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolFiles

struct FileItemDecodingTests {
    private struct PageEnvelope: Decodable { let data: FilePage }
    private struct ItemEnvelope: Decodable { let data: FileItem }
    private struct ContentEnvelope: Decodable { let data: FileContent }

    @Test("第一页夹具 JSON 能解码，每个字段都落到对应的属性上")
    func decodeFirstPage() throws {
        let envelope: PageEnvelope = try Fixture.decode(from: "files/list-page1.json")
        let items = envelope.data.items
        #expect(items.map(\.id) == [103, 102, 101])
        #expect(envelope.data.hasMore)
        #expect(items[1].name == "a1B234.png")
        #expect(items[1].originalName == "假期照片.png")
        #expect(items[1].size == 2048)
        #expect(items[1].contentType == "image/png")
        #expect(items[1].createdAt == "2026-12-01T08:15:30Z")
        #expect(items[0].originalName.count > 30)
        #expect(items[0].contentType == "video/mp4")
    }

    @Test("最后一页：has_more 为假")
    func decodeLastPage() throws {
        let envelope: PageEnvelope = try Fixture.decode(from: "files/list-page2.json")
        #expect(envelope.data.items.map(\.id) == [100])
        #expect(!envelope.data.hasMore)
    }

    @Test("空列表夹具 JSON 能解码")
    func decodeEmptyPage() throws {
        let envelope: PageEnvelope = try Fixture.decode(from: "files/list-empty.json")
        #expect(envelope.data.items.isEmpty)
        #expect(!envelope.data.hasMore)
    }

    @Test("上传成功的响应是一条文件记录")
    func decodeUploadResult() throws {
        let envelope: ItemEnvelope = try Fixture.decode(from: "files/upload-success.json")
        #expect(envelope.data.id == 201)
        #expect(envelope.data.originalName == "新图.jpg")
        #expect(envelope.data.contentType == "image/jpeg")
    }

    @Test("读文本的响应带 content 字段")
    func decodeFileContent() throws {
        let envelope: ContentEnvelope = try Fixture.decode(from: "files/content-text.json")
        #expect(envelope.data.content == "hello")
    }
}
