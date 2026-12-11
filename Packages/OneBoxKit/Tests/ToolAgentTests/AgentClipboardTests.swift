import OneBoxDesign
import Testing

@testable import ToolAgent

/// 复制的反馈：成功说「已复制」，系统不让写时说明原因。
@MainActor
struct AgentClipboardTests {
    /// StubbornPasteboard 把写进去的东西悄悄丢掉，像系统拒绝了写入。
    private final class StubbornPasteboard: PasteboardWriting {
        var string: String? {
            get { nil }
            set {}
        }
    }

    private final class MemoryPasteboard: PasteboardWriting {
        var string: String?
    }

    @Test("复制成功：文字进了剪贴板，提示「已复制」")
    func copies() {
        let toasts = ToastCenter()
        let pasteboard = MemoryPasteboard()
        AgentClipboard.copy("$ df -h", toasts: toasts, pasteboard: pasteboard)
        #expect(pasteboard.string == "$ df -h")
        #expect(toasts.toasts.map(\.message) == ["已复制"])
        #expect(toasts.toasts.first?.kind == .success)
    }

    @Test("系统不让写：提示原因，不假装成功")
    func refused() {
        let toasts = ToastCenter()
        AgentClipboard.copy("内容", toasts: toasts, pasteboard: StubbornPasteboard())
        #expect(toasts.toasts.map(\.message) == [Clipboard.refusedMessage])
        #expect(toasts.toasts.first?.kind == .error)
    }
}
