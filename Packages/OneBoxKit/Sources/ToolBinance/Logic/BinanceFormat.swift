import Foundation
import OneBoxCore

/// BinanceTone 是盈亏颜色：涨红跌绿，0.00 不上色。
public enum BinanceTone: Sendable, Equatable {
    case rise, fall, neutral
}

/// BinanceFormat 对齐 Web 的 `format.ts` 与设计文档第 5 节数字格式。
public enum BinanceFormat {
    private static let zero = "0.00"
    private static let calendarZero = "0.0"

    /// price 按小数位写、不加千分位。
    public static func price(_ value: Double, decimals: Int) -> String {
        guard value.isFinite else { return Format.noFigure }
        let body = Format.toFixed(abs(value), decimals)
        return value < 0 ? "-" + body : body
    }

    /// pairName 是卡片标题上写的币种：去掉合约名末尾的 USDT，别的业务文案仍用完整合约名。
    public static func pairName(_ symbol: String) -> String {
        symbol.hasSuffix("USDT") ? String(symbol.dropLast(4)) : symbol
    }

    /// liquidationPrice 强平价格：大于 10 万说明价格永远碰不到（写 `--`），没有给（0）写 `—`。
    public static func liquidationPrice(_ value: Double, decimals: Int) -> String {
        if value > 100_000 { return "--" }
        return value > 0 ? price(value, decimals: decimals) : Format.noFigure
    }

    /// qty 最多 `decimals` 位并去掉多余的 0；金额类仍带千分位。
    public static func qty(_ value: Double, decimals: Int) -> String {
        signed(value, minFraction: 0, maxFraction: decimals)
    }

    public static func money(_ value: Double, sign: Bool = false) -> String {
        let body = Format.grouped(abs(value), minFraction: 2, maxFraction: 2)
        if body == zero { return body }
        if value < 0 { return "-" + body }
        return sign ? "+" + body : body
    }

    public static func dollar(_ value: Double) -> String {
        let body = money(abs(value))
        if body == zero { return "$" + body }
        return value < 0 ? "-$" + body : "+$" + body
    }

    public static func percent(_ ratio: Double?, sign: Bool = false) -> String {
        guard let ratio, ratio.isFinite else { return Format.noFigure }
        let body = Format.grouped(abs(ratio) * 100, minFraction: 2, maxFraction: 2) + "%"
        if body == zero + "%" { return body }
        if ratio < 0 { return "-" + body }
        return sign ? "+" + body : body
    }

    public static func tone(_ value: Double) -> BinanceTone {
        if Format.grouped(abs(value), minFraction: 2, maxFraction: 2) == zero { return .neutral }
        return value > 0 ? .rise : .fall
    }

    public static func changePct(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Format.noFigure }
        let body = Format.grouped(abs(value), minFraction: 2, maxFraction: 2) + "%"
        if value > 0 { return "+" + body }
        if value < 0 { return "-" + body }
        return body
    }

    public static func calendarPnl(_ value: Double) -> String {
        Format.grouped(abs(value), minFraction: 1, maxFraction: 1)
    }

    public static func calendarTone(_ value: Double) -> BinanceTone {
        if calendarPnl(value) == calendarZero { return .neutral }
        return value > 0 ? .rise : .fall
    }

    public static func calendarSense(_ value: Double) -> String {
        if calendarPnl(value) == calendarZero { return "" }
        return value > 0 ? BinanceStatsMessages.profit : BinanceStatsMessages.loss
    }

    public static func abbreviatedCalendarPnl(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let rounded = (abs(value) * 10).rounded(.toNearestOrAwayFromZero) / 10
        if rounded < 1000 { return calendarPnl(value) }
        let thousands = Format.toFixed(rounded / 1000, 1)
        return (thousands.hasSuffix(".0") ? String(thousands.dropLast(2)) : thousands) + "k"
    }

    public static func sideName(_ side: BinanceSide) -> String {
        side == .long ? "多头" : "空头"
    }

    private static func signed(_ value: Double, minFraction: Int, maxFraction: Int) -> String {
        let body = Format.grouped(abs(value), minFraction: minFraction, maxFraction: maxFraction)
        return value < 0 ? "-" + body : body
    }
}
