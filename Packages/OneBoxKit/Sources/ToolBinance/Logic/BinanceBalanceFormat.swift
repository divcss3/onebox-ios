import Foundation
import OneBoxCore

/// BinanceBalanceFormat 是钱包余额的显示格式：按十进制字符串分组、至少两位小数，不转 float；口径对齐 Web `formatBalance`。
public enum BinanceBalanceFormat {
    public static func usdt(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Format.noFigure }
        let negative = trimmed.hasPrefix("-")
        let unsigned = negative ? String(trimmed.dropFirst()) : trimmed
        let parts = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let wholePart = parts.first, !wholePart.isEmpty,
            wholePart.allSatisfy({ $0.isNumber })
        else { return trimmed }
        let fractionPart = parts.count == 2 ? String(parts[1]) : ""
        guard fractionPart.allSatisfy({ $0.isNumber }), parts.count == 1 || !fractionPart.isEmpty else {
            return trimmed
        }
        var whole = String(wholePart)
        while whole.count > 1 && whole.hasPrefix("0") { whole.removeFirst() }
        let grouped = groupThousands(whole)
        var fraction = fractionPart
        while fraction.hasSuffix("0") { fraction.removeLast() }
        while fraction.count < 2 { fraction += "0" }
        return (negative ? "-" : "") + grouped + "." + fraction
    }

    private static func groupThousands(_ digits: String) -> String {
        var out = ""
        let chars = Array(digits)
        for (index, char) in chars.enumerated() {
            if index > 0 && (chars.count - index) % 3 == 0 { out.append(",") }
            out.append(char)
        }
        return out
    }
}
