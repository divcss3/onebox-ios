import Testing

@testable import ToolFiles

struct FileSymbolTests {
    @Test(
        "按 MIME 类型挑图标，认不出的用通用文档图标",
        arguments: [
            ("image/png", "photo"), ("video/mp4", "film"), ("application/pdf", "doc.richtext"),
            ("text/plain", "doc.text"), ("application/zip", "doc.zipper"), ("application/x-archive", "doc.zipper"),
            ("application/octet-stream", "doc"), ("", "doc"),
        ])
    func picksASymbol(contentType: String, symbol: String) {
        #expect(FileSymbol.name(for: contentType) == symbol)
    }

    @Test("类型的大小写不影响判断")
    func ignoresCase() {
        #expect(FileSymbol.name(for: "IMAGE/PNG") == "photo")
        #expect(FileSymbol.name(for: "Application/PDF") == "doc.richtext")
    }
}
