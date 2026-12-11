import OneBoxDesign
import Testing

@MainActor
final class MemoryPasteboard: PasteboardWriting {
    var string: String?
}

@MainActor
struct ClipboardTests {
    @Test("复制成功时剪贴板内容与原文相同")
    func copySucceeds() {
        let board = MemoryPasteboard()
        #expect(Clipboard.copy("https://box.example.test/file/a1B234.png", pasteboard: board))
        #expect(board.string == "https://box.example.test/file/a1B234.png")
    }
}
