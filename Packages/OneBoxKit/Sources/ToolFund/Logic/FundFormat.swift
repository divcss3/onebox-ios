import Foundation
import OneBoxCore

/// FundTone 是一个金额的涨跌语气：红涨绿跌，零用正文色。
public enum FundTone: Sendable, Equatable {
    case rise, fall, neutral
}

/// FundFormat 是基金页上金额、份额与涨跌幅的写法，口径逐条对应 Web 的 `format.ts`：两个客户端对同一个数该写出同一串字。
public enum FundFormat {
    /// money 是金额：千分位、两位小数；`sign` 为真时正数前加「+」、负数前加「-」，零不带号。
    /// 负零当作零。
    public static func money(_ value: Double, sign: Bool = false) -> String {
        guard value.isFinite else { return Format.noFigure }
        let n = value == 0 ? 0 : value
        let body = Format.grouped(abs(n), minFraction: 2, maxFraction: 2)
        if sign {
            if n > 0 { return "+" + body }
            if n < 0 { return "-" + body }
            return body
        }
        return n < 0 ? "-" + body : body
    }

    /// shares 是份额：千分位、最多四位小数，整数不带小数点。
    public static func shares(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let n = value == 0 ? 0 : value
        let body = Format.grouped(abs(n), minFraction: 0, maxFraction: 4)
        return n < 0 ? "-" + body : body
    }

    /// tone 按数的正负定语气；负零当作零。
    public static func tone(_ value: Double) -> FundTone {
        if value > 0 { return .rise }
        if value < 0 { return .fall }
        return .neutral
    }

    /// change 是日涨跌幅「+1.23%」「-0.50%」「0.00%」：正数带「+」，两位小数照 JavaScript 的 `toFixed(2)`。
    public static func change(_ pct: Double) -> String {
        (pct > 0 ? "+" : "") + Format.toFixed(pct, 2) + "%"
    }

    /// plain 是一个数按 JavaScript 的 `String(number)` 写出来：整数不带小数点（定投的 100 元写成「100」，不是「100.0」）。
    public static func plain(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return "\(value)"
    }
}

// MARK: 盈亏日历与曲线坐标轴

extension FundFormat {
    /// calendarPl 是盈亏日历里的金额：一位小数（两位在窄格子里容易溢出），带正负号；四舍五入后是 0.0 的不带号。
    /// 舍入与 `money` 同一个口径：按人看到的十进制数四舍五入（12.35 写成 +12.4）。
    public static func calendarPl(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let body = Format.grouped(abs(value), minFraction: 1, maxFraction: 1)
        if body == "0.0" { return body }
        return (value < 0 ? "-" : "+") + body
    }

    /// calendarTone 是盈亏日历的涨跌语气：按显示出来的数字定，读作 0.0 的不上红绿。
    public static func calendarTone(_ value: Double) -> FundTone {
        guard calendarPl(value) != "0.0", value.isFinite else { return .neutral }
        return value > 0 ? .rise : .fall
    }

    /// abbreviatedCalendarPl 是日历格里数字过长时的写法：一万以上用「万」，免得撑破格子（+1.2万、-2万）。
    public static func abbreviatedCalendarPl(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let magnitude = abs(value)
        guard magnitude >= 10_000 else { return calendarPl(value) }
        var body = Format.toFixed(magnitude / 10_000, 1)
        if body.hasSuffix(".0") { body.removeLast(2) }
        return (value > 0 ? "+" : "-") + body + "万"
    }

    /// axisTick 是曲线纵轴刻度的文字：千分位，只写需要的小数位（整数不带小数点），正数不加「+」，也没有负零。
    public static func axisTick(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        // 小到这个程度的数，在这条轴上就是零。
        let n = abs(value) < 1e-9 ? 0 : value
        let body = Format.grouped(abs(n), minFraction: 0, maxFraction: 6)
        return n < 0 ? "-" + body : body
    }
}
