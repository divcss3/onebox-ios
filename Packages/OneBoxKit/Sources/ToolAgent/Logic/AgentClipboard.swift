import OneBoxDesign

/// AgentClipboard 是对话里「复制」的做法：写进剪贴板，成功说一声「已复制」，系统不让写（写进去又读不回来）时也要说。
@MainActor
enum AgentClipboard {
    static func copy(_ text: String, toasts: ToastCenter, pasteboard: any PasteboardWriting = SystemPasteboard()) {
        if Clipboard.copy(text, pasteboard: pasteboard) {
            toasts.success(AgentMessages.copied)
        } else {
            toasts.error(Clipboard.refusedMessage)
        }
    }
}
