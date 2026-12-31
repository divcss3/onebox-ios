import Foundation
import OneBoxCore

/// FilesEditing 判断哪些文件能在线编辑，以及编辑内容的大小规则，与 Web 的 `editable.ts` 和 `EditFileDialog.vue` 同口径。
public enum FilesEditing {
    /// isEditable 为真表示文件被识别为 text/plain 且没超过在线编辑上限。
    public static func isEditable(_ file: FileItem) -> Bool {
        let mediaType =
            file.contentType.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        return mediaType == "text/plain" && file.size <= Timeouts.maxEditBytes
    }

    /// isTooLarge 按 UTF-8 字节数判断，和后端保存时的限制一致。
    public static func isTooLarge(_ text: String) -> Bool {
        text.utf8.count > Timeouts.maxEditBytes
    }
}
