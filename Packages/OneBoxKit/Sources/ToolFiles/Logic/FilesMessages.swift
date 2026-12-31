import Foundation
import OneBoxCore
import OneBoxDesign

/// FilesMessages 是文件管理页面上固定的中文。标了「iOS 独有」的几条之外，
/// 都与 Web 的 `FilesView.vue` 与 `FileRow.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
public enum FilesMessages {
    public static let uploadTooLarge = "文件不能超过 100 MB"
    public static let uploaded = "已上传"
    public static let linkCopied = "已复制链接"
    /// copyFailed 是 iOS 独有的：手机上没有「手动选中」可言，系统不让写剪贴板就只能说一声。
    public static let copyFailed = Clipboard.refusedMessage
    public static let deleted = "已删除"
    public static let loadFailureTitle = "无法加载文件"
    public static let emptyList = "还没有文件，上传第一个吧。"
    public static let uploading = "上传中…"
    public static let loadMore = "加载更多"
    /// cancelUpload 是 iOS 独有的：Web 没有取消上传，手机上传大文件走蜂窝网时需要一条退路。
    public static let cancelUpload = "取消上传"
    public static let uploadHint = "单个文件最大 100 MB。文件通过公开链接访问，知道链接的人都能打开。"
    /// deleteTitle 是 iOS 独有的：Web 是行内两步确认，iOS 是系统弹窗，弹窗要有标题。
    public static let deleteTitle = "删除文件？"

    /// deleteMessage 是删除确认框的正文，iOS 独有：写明后果，因为后端是真的把磁盘上的文件删掉。
    public static func deleteMessage(_ originalName: String) -> String {
        "「\(originalName)」删除后无法恢复，它的公开链接也会立刻失效。"
    }

    public static let edit = "编辑"
    public static let editTitle = "编辑文件"
    public static let editContentLabel = "文件内容"
    public static let editHint = "最多 5 MB"
    public static let editLoadFailureTitle = "无法读取文件"
    public static let cancel = "取消"
    public static let save = "保存"
    public static let saved = "已保存"
    public static let emptyContent = "文件是空的"
    public static let editTooLarge = "在线编辑的文本不能超过 5 MB"
}
