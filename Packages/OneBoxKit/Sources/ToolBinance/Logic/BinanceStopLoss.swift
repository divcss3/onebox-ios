import Foundation

/// BinanceStopLoss 是止损参考价的校验与折算，口径对齐 Web 的 `stopLoss.ts`。
public enum BinanceStopLoss {
    public struct Validation: Sendable, Equatable {
        public let amount: Double?
        public let error: String
    }

    /// validate 校验输入：只能填负数（例如 -100），留空表示清除。
    public static func validate(_ text: String) -> Validation {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "－", with: "-")
        if trimmed.isEmpty {
            return Validation(amount: 0, error: "")
        }
        let negative = trimmed.hasPrefix("-")
        let unsigned = negative ? String(trimmed.dropFirst()) : trimmed
        let parts = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2, !parts[0].isEmpty else {
            return Validation(amount: nil, error: BinanceMessages.stopLossInvalid)
        }
        if parts.count == 2 && parts[1].isEmpty {
            return Validation(amount: nil, error: BinanceMessages.stopLossInvalid)
        }
        let digits = CharacterSet(charactersIn: "0123456789")
        guard parts.allSatisfy({ $0.unicodeScalars.allSatisfy({ digits.contains($0) }) }),
            let value = Double(trimmed), value.isFinite
        else {
            return Validation(amount: nil, error: BinanceMessages.stopLossInvalid)
        }
        if !negative || value >= 0 {
            return Validation(amount: nil, error: BinanceMessages.stopLossMustBeNegative)
        }
        if parts.count == 2 && parts[1].count > 2 {
            return Validation(amount: nil, error: BinanceMessages.stopLossTooPrecise)
        }
        return Validation(amount: value, error: "")
    }

    /// price 把亏损金额折算成持仓方向的止损价；亏损过大时返回 nil。
    public static func price(
        side: BinanceSide, qty: Double, entry: Double, decimals: Int, lossAmount: Double
    ) -> Double? {
        guard lossAmount.isFinite, lossAmount < 0, qty > 0, entry > 0 else { return nil }
        let distance = abs(lossAmount) / qty
        let raw = side == .long ? entry - distance : entry + distance
        guard raw.isFinite, raw > 0 else { return nil }
        let d = max(0, min(8, decimals))
        let factor = pow(10, Double(d))
        return (raw * factor).rounded() / factor
    }

    /// inputText 把已保存的亏损金额填回输入框，去掉多余的 0。
    public static func inputText(_ amount: Double) -> String {
        guard amount.isFinite, amount < 0 else { return "" }
        let rounded = (amount * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
