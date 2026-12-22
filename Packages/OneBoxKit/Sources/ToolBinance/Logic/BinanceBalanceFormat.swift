import Foundation
import OneBoxCore

/// BinanceBalanceFormat 是钱包余额的显示格式：按十进制字符串四舍五入到两位小数并加千分位，不转 float；口径对齐 Web `formatBalance`。
public enum BinanceBalanceFormat {
    /// dollar 在格式化后的金额前加 `$`，负数把负号写在 `$` 前；读不到仍是 `—`。
    public static func dollar(_ text: String) -> String {
        let body = usdt(text)
        guard body != Format.noFigure else { return body }
        return body.hasPrefix("-") ? "-$" + String(body.dropFirst()) : "$" + body
    }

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
        let padded = fractionPart + "000"
        let thirdIndex = padded.index(padded.startIndex, offsetBy: 2)
        var digits = Array(whole + String(padded.prefix(2)))
        if (padded[thirdIndex].wholeNumberValue ?? 0) >= 5 {
            var i = digits.count - 1
            while i >= 0 {
                let value = digits[i].wholeNumberValue ?? 0
                if value < 9 {
                    digits[i] = Character(String(value + 1))
                    break
                }
                digits[i] = "0"
                i -= 1
            }
            if i < 0 { digits.insert("1", at: 0) }
        }
        let rounded = String(digits)
        let roundedWhole = String(rounded.prefix(rounded.count - 2))
        let fraction = String(rounded.suffix(2))
        if roundedWhole == "0" && fraction == "00" { return "0.00" }
        return (negative ? "-" : "") + groupThousands(roundedWhole) + "." + fraction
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
