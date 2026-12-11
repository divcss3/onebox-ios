import Foundation
import Testing

@testable import OneBoxCore

@Suite("MultipartForm：流式写盘")
struct MultipartFormTests {
    private func scratch(_ name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(name)
    }

    private func file(_ data: Data, named name: String = "source.bin") throws -> URL {
        let url = try scratch(name)
        try data.write(to: url)
        return url
    }

    /// 字节取值有周期但不与块大小对齐，块的拼接顺序错了、漏了、重了都会被认出来。
    private func payload(count: Int) -> Data {
        Data((0..<count).map { UInt8(truncatingIfNeeded: ($0 * 7) % 251) })
    }

    @Test("文件段按块复制：跨好几个块的文件，与整段放在内存里的编码逐字节相同")
    func streamedFileMatchesTheInMemoryEncoding() throws {
        let content = payload(count: 200_000)
        var inMemory = MultipartForm(boundary: "TestBoundary")
        inMemory.append(name: "note", value: "你好")
        inMemory.append(name: "file", filename: "a.bin", contentType: "application/octet-stream", data: content)
        var streamed = MultipartForm(boundary: "TestBoundary")
        streamed.append(name: "note", value: "你好")
        streamed.append(
            name: "file", filename: "a.bin", contentType: "application/octet-stream",
            fileURL: try file(content))

        let destination = try scratch("body.multipart")
        try streamed.writeEncoded(to: destination)

        #expect(try Data(contentsOf: destination) == inMemory.encoded())
    }

    @Test("空文件也是合法的一段，结尾仍是收尾分隔串加 CRLF")
    func anEmptyFileStillMakesAWellFormedPart() throws {
        var form = MultipartForm(boundary: "B")
        form.append(name: "file", filename: "empty.txt", contentType: "text/plain", fileURL: try file(Data()))

        let destination = try scratch("body.multipart")
        try form.writeEncoded(to: destination)

        let text = String(decoding: try Data(contentsOf: destination), as: UTF8.self)
        #expect(
            text
                == "--B\r\nContent-Disposition: form-data; name=\"file\"; filename=\"empty.txt\"\r\n"
                + "Content-Type: text/plain\r\n\r\n\r\n--B--\r\n")
    }

    @Test("目标文件已经存在：整个被覆盖，不留旧内容")
    func overwritesAnExistingDestination() throws {
        let destination = try file(Data(repeating: 0x58, count: 500_000), named: "body.multipart")
        var form = MultipartForm(boundary: "B")
        form.append(name: "a", value: "1")

        try form.writeEncoded(to: destination)

        #expect(try Data(contentsOf: destination) == form.encoded())
    }

    @Test("源文件不存在：抛错，不悄悄写出一份残缺的体")
    func aMissingSourceFileThrows() throws {
        var form = MultipartForm(boundary: "B")
        form.append(
            name: "file", filename: "gone.bin", contentType: "application/octet-stream",
            fileURL: try scratch("never-created.bin"))

        #expect(throws: (any Error).self) { try form.writeEncoded(to: try scratch("body.multipart")) }
    }

    @Test("文件名里的引号与换行按浏览器的做法转义，头不会被截断")
    func escapesQuotesAndNewlinesInTheFilename() throws {
        var form = MultipartForm(boundary: "B")
        form.append(
            name: "file", filename: "a\"b\r\nc.txt", contentType: "text/plain", fileURL: try file(Data("x".utf8)))

        let destination = try scratch("body.multipart")
        try form.writeEncoded(to: destination)

        let text = String(decoding: try Data(contentsOf: destination), as: UTF8.self)
        #expect(text.contains("filename=\"a%22b%0D%0Ac.txt\""))
        #expect(!text.contains("a\"b"))
    }
}
