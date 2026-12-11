import UIKit

/// PasteboardWriting 是可替换的剪贴板写入口，测试里换成内存实现。
@MainActor
public protocol PasteboardWriting: AnyObject {
    var string: String? { get set }
}

/// SystemPasteboard 写系统剪贴板。
@MainActor
public final class SystemPasteboard: PasteboardWriting {
    public init() {}

    public var string: String? {
        get { UIPasteboard.general.string }
        set { UIPasteboard.general.string = newValue }
    }
}

/// Clipboard 把文字复制到剪贴板；失败时返回 false，由调用方决定是否提示。
@MainActor
public enum Clipboard {
    /// refusedMessage 是系统不让写剪贴板时的提示：iOS 独有，Web 的浏览器自己会提示。各工具共用这一句，别各写一份。
    public nonisolated static let refusedMessage = "无法写入剪贴板，请稍后再试"

    /// copy 写入剪贴板；系统拒绝时返回 false。
    public static func copy(_ text: String, pasteboard: PasteboardWriting = SystemPasteboard()) -> Bool {
        pasteboard.string = text
        return pasteboard.string == text
    }
}
