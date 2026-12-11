import Foundation
import OneBoxCore
import Testing

@testable import ToolFiles

struct PublicFileURLTests {
    @Test("公开链接在本站 /file 下，拿到地址的人就能打开")
    func basic() {
        let server = ServerAddress("https://box.example.test")!
        let url = PublicFileURL.make(server: server, name: "a1B234.png")
        #expect(url?.absoluteString == "https://box.example.test/file/a1B234.png")
    }

    @Test("保留站点端口")
    func port() {
        let server = ServerAddress("https://box.example.test:3015")!
        #expect(
            PublicFileURL.make(server: server, name: "a1B234.png")?.absoluteString
                == "https://box.example.test:3015/file/a1B234.png")
    }

    @Test("download 为真时加查询串")
    func download() {
        let server = ServerAddress("https://box.example.com")!
        #expect(
            PublicFileURL.make(server: server, name: "a1B234.png", download: true)?.absoluteString
                == "https://box.example.com/file/a1B234.png?download=1")
    }
}
