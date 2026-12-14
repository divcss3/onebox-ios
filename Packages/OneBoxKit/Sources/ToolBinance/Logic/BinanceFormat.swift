import Foundation
import OneBoxCore

/// BinanceTone 是一个盈亏数的颜色：盈利红、亏损绿（和基金页一致），显示出来是 0.00 的不上色。
public enum BinanceTone: Sendable, Equatable {
    case rise, fall, neutral
}

/// BinanceFormat 是币安页上价格、数量与盈亏的写法，口径逐条对应 Web 的 `format.ts`：两个客户端对同一个数该写出同一串字。
/// 舍入交给 `Format.grouped`，它与 Web 的 `Intl.NumberFormat` 一致。
public enum BinanceFormat {
    private static let zero = "0.00"
    private static let calendarZero = "0.0"

    /// price 是价格：千分位、两位小数（QQQUSDT 的最小价位是 0.01）。
    public static func price(_ value: Double) -> String {
        signed(value, minFraction: 2, maxFraction: 2)
    }

    /// qty 是数量：千分位，去掉多余的小数，最多四位。
    public static func qty(_ value: Double) -> String {
        signed(value, minFraction: 0, maxFraction: 4)
    }

    /// money 是金额（美元）：千分位、两位小数；`sign` 时盈利带「+」。
    /// 四舍五入后是 0.00 的数不带任何符号：「-0.00」和「+0.00」会让人以为有盈亏。
    public static func money(_ value: Double, sign: Bool = false) -> String {
        let body = Format.grouped(abs(value), minFraction: 2, maxFraction: 2)
        if body == zero { return body }
        if value < 0 { return "-" + body }
        return sign ? "+" + body : body
    }

    /// dollar 是持仓标题右侧的盈亏：「+$7.04」「-$3.50」；四舍五入后是 0.00 的不带正负号（「$0.00」），理由同 `money`。
    public static func dollar(_ value: Double) -> String {
        let body = money(abs(value))
        if body == zero { return "$" + body }
        return value < 0 ? "-$" + body : "+$" + body
    }

    /// percent 是收益率：0.0123 写成「1.23%」；`sign` 时盈利带「+」。不是有限数字时给破折号。
    public static func percent(_ ratio: Double, sign: Bool = false) -> String {
        guard ratio.isFinite else { return Format.noFigure }
        let body = Format.grouped(abs(ratio) * 100, minFraction: 2, maxFraction: 2) + "%"
        if body == zero + "%" { return body }
        if ratio < 0 { return "-" + body }
        return sign ? "+" + body : body
    }

    /// tone 按显示出来的数字定颜色：读作 0.00 的不上色。
    public static func tone(_ value: Double) -> BinanceTone {
        if Format.grouped(abs(value), minFraction: 2, maxFraction: 2) == zero { return .neutral }
        return value > 0 ? .rise : .fall
    }

    /// calendarPnl 是日历格里的盈亏：一位小数，格子窄、两位小数放不下；不带正负号，盈亏靠红绿区分。
    /// 舍入按人看到的十进制数四舍五入（12.35 → 12.4），不按它的二进制近似值（那会得到 12.3）。
    public static func calendarPnl(_ value: Double) -> String {
        Format.grouped(abs(value), minFraction: 1, maxFraction: 1)
    }

    /// calendarTone 是日历格里的涨跌色：按显示出来的数字定，读作 0.0 的不上红绿。
    public static func calendarTone(_ value: Double) -> BinanceTone {
        if calendarPnl(value) == calendarZero { return .neutral }
        return value > 0 ? .rise : .fall
    }

    /// calendarSense 是日历格里盈亏的文字说法，给读屏软件：格子里没有正负号，只剩颜色，读屏软件看不见。读作 0.0 的不说。
    public static func calendarSense(_ value: Double) -> String {
        if calendarPnl(value) == calendarZero { return "" }
        return value > 0 ? BinanceStatsMessages.profit : BinanceStatsMessages.loss
    }

    /// abbreviatedCalendarPnl 是月历里一格的盈亏：一格只有七分之一周宽，≥ 1000 时用 k 缩写（`1.2k`），避免撑破格子；其余同 `calendarPnl`。
    /// 四舍五入之后才到一千的（999.96）也要缩写，否则格子里是 `1,000.0`。
    public static func abbreviatedCalendarPnl(_ value: Double) -> String {
        guard value.isFinite else { return Format.noFigure }
        let rounded = (abs(value) * 10).rounded(.toNearestOrAwayFromZero) / 10
        if rounded < 1000 { return calendarPnl(value) }
        let thousands = Format.toFixed(rounded / 1000, 1)
        return (thousands.hasSuffix(".0") ? String(thousands.dropLast(2)) : thousands) + "k"
    }

    /// sideLabel 是动作里的叫法：做多、做空。
    public static func sideLabel(_ side: BinanceSide) -> String {
        side == .long ? "做多" : "做空"
    }

    /// sideName 是方向本身的叫法：多头、空头。账户是双向持仓，页面上两个方向各一块，标题用它。
    public static func sideName(_ side: BinanceSide) -> String {
        side == .long ? "多头" : "空头"
    }

    /// profitText 是发给云服务的美元金额文本：开仓的 `tp_usd` 固定一位小数（"8.0"、"12.0"）。
    /// 这段文本原样发给云服务（它按十进制精确解析），所以不带千分位，也不经过会出浮点噪声的运算。
    public static func profitText(_ value: Double) -> String {
        Format.toFixed(value, 1)
    }

    /// protect 是止盈单的状态，一句话；nil 是云服务不管理的持仓。
    public static func protect(_ protect: BinanceProtect?) -> String {
        guard let protect else { return BinanceMessages.protectNone }
        switch protect.status {
        case BinanceProtect.working:
            return price(protect.price)
        case BinanceProtect.missing:
            return protect.price > 0
                ? BinanceMessages.protectMissingAt(price(protect.price)) : BinanceMessages.protectMissing
        default:
            guard let reason = protect.error, !reason.isEmpty else { return BinanceMessages.protectFailed }
            return BinanceMessages.protectFailedWith(reason)
        }
    }

    private static func signed(_ value: Double, minFraction: Int, maxFraction: Int) -> String {
        let body = Format.grouped(abs(value), minFraction: minFraction, maxFraction: maxFraction)
        return value < 0 ? "-" + body : body
    }
}
