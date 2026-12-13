import Foundation

/// BinanceEntryPrice 校验挂单价格输入，与 Web 的 `entryPrice.ts`、OneBox 后端逐字一致。
enum BinanceEntryPrice {
    static let formatError =
        "挂单价格格式不对：只能写数字与一个小数点，例如 604.40；留空则做多挂买一价、做空挂卖一价。"
    static let placeholder = "留空则做多挂买一价、做空挂卖一价"

    private static let pattern = try! NSRegularExpression(pattern: #"^[0-9]+(\.[0-9]+)?$"#)

    /// error 通过时返回 nil，否则返回要显示在输入框下的错误。
    static func error(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.count > 32 { return formatError }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        if pattern.firstMatch(in: trimmed, range: range) == nil { return formatError }
        return nil
    }

    /// forAPI 去掉首尾空白；空串表示请求里不出现 price 字段。
    static func forAPI(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
