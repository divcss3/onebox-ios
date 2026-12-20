import Foundation

/// BinanceOrderEditField 是委托卡上点开修改的那一项。
public enum BinanceOrderEditField: String, Sendable, Equatable {
    case price
    case qty
}

/// BinanceOrderEdit 是改单与手动平仓共用的校验，口径对齐 Web 的 `orderEdit.ts`。
public enum BinanceOrderEdit {
    /// 普通限价单可以改价改量；条件单（id 以 a 开头）只能撤单。
    public static func isEditable(_ order: BinanceOrder) -> Bool {
        order.id.hasPrefix("o")
    }

    /// 这张委托是否在平仓。
    public static func closes(_ order: BinanceOrder) -> Bool {
        let opens = (order.side == .buy) == (order.positionSide == .long)
        return !opens
    }

    /// 这个持仓对应的最新一张可改价平仓限价委托；没有时返回 nil。
    public static func closeOrder(for position: BinancePosition, orders: [BinanceOrder]) -> BinanceOrder? {
        orders
            .filter {
                $0.symbol == position.symbol && $0.positionSide == position.side && closes($0) && isEditable($0)
            }
            .max { $0.time < $1.time }
    }

    public static func validatePrice(_ text: String, decimals: Int) -> String {
        guard let parsed = parse(text) else { return BinanceMessages.invalidNumber }
        if parsed.value <= 0 { return BinanceMessages.priceMustBePositive }
        if parsed.fraction.count > decimals { return BinanceMessages.priceTooPrecise(decimals) }
        return ""
    }

    public static func validateQty(_ text: String, decimals: Int, maxQty: Double?) -> String {
        guard let parsed = parse(text) else { return BinanceMessages.invalidNumber }
        if parsed.value <= 0 { return BinanceMessages.qtyMustBePositive }
        if parsed.fraction.count > decimals { return BinanceMessages.qtyTooPrecise(decimals) }
        if let maxQty, parsed.value > maxQty { return BinanceMessages.qtyExceedsPosition }
        return ""
    }

    private static func parse(_ text: String) -> (value: Double, fraction: String)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let negative = trimmed.hasPrefix("-")
        let unsigned = negative ? String(trimmed.dropFirst()) : trimmed
        let parts = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        let whole = parts[0]
        let fractionPart = parts.count == 2 ? String(parts[1]) : ""
        guard !whole.isEmpty, !fractionPart.isEmpty || parts.count == 1 else { return nil }
        let digits = CharacterSet(charactersIn: "0123456789")
        guard whole.unicodeScalars.allSatisfy({ digits.contains($0) }),
            fractionPart.unicodeScalars.allSatisfy({ digits.contains($0) })
        else { return nil }
        guard let value = Double(trimmed), value.isFinite else { return nil }
        var fraction = fractionPart
        while fraction.hasSuffix("0") { fraction.removeLast() }
        return (value, fraction)
    }
}
