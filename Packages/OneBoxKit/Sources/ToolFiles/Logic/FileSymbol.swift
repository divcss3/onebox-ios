import Foundation

/// FileSymbol 按 MIME 类型选 SF Symbol，颜色不是唯一信号，图标只作辅助辨认。
public enum FileSymbol {
    public static func name(for contentType: String) -> String {
        let lower = contentType.lowercased()
        if lower.hasPrefix("image/") { return "photo" }
        if lower.hasPrefix("video/") { return "film" }
        if lower.contains("pdf") { return "doc.richtext" }
        if lower.hasPrefix("text/") { return "doc.text" }
        if lower.contains("zip") || lower.contains("archive") { return "doc.zipper" }
        return "doc"
    }
}
