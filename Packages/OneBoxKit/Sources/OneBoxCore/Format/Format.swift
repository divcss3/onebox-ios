import Foundation

/// Format 是页面上数字与时间的统一写法，口径逐条对应 Web 的 `utils/format.ts`，两个客户端对同一个数该写出同一串字。
public enum Format {
    /// noFigure 是"没有数字"的占位：读不到、不适用、还在加载。
    public static let noFigure = "—"

    private static let sizeUnits = ["B", "KB", "MB", "GB", "TB", "PB"]

    /// duration 把秒数写成「1 天 3 小时」这样的两级写法：取最大的非零单位，紧随其后的单位也非零时一并带上。
    /// 小数部分舍掉，负数、NaN 与无穷当作 0。
    public static func duration(_ seconds: Double) -> String {
        // 1e15 秒远超任何有意义的时长，只是防止转成整数时溢出。
        var rest = seconds.isFinite ? Int(min(max(0, seconds.rounded(.down)), 1e15)) : 0
        let units: [(seconds: Int, name: String)] = [(86_400, "天"), (3600, "小时"), (60, "分钟"), (1, "秒")]
        let counts = units.map { unit -> (count: Int, name: String) in
            let count = rest / unit.seconds
            rest -= count * unit.seconds
            return (count, unit.name)
        }
        guard let first = counts.firstIndex(where: { $0.count > 0 }) else { return "0 秒" }
        return counts[first..<min(first + 2, counts.count)]
            .filter { $0.count > 0 }
            .map { "\($0.count) \($0.name)" }
            .joined(separator: " ")
    }

    /// bytes 写字节数，最大写到 MB，一位小数且为零时省略（`1.5 KB`、`1 MB`）。负数与 NaN 当作没有字节。
    public static func bytes(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes > 0 else { return "0 B" }
        if bytes < 1024 { return "\(Int(bytes.rounded(.down))) B" }
        let (divisor, unit) = bytes < 1024 * 1024 ? (1024.0, "KB") : (1024.0 * 1024, "MB")
        return "\(dropTrailingZero(oneDecimal(bytes / divisor))) \(unit)"
    }

    /// size 写大小或速率：二进制单位、一位小数、一直写到 PB；不到 1 KB 的取整写 B。
    /// 读不到（负数、NaN、无穷）写 `noFigure`。
    public static func size(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 0 else { return noFigure }
        if bytes < 1024 { return "\(Int(bytes.rounded())) B" }
        var value = bytes
        var unit = 0
        while value >= 1024, unit < sizeUnits.count - 1 {
            value /= 1024
            unit += 1
        }
        // 四舍五入后会写成 1024.0 的，进一位写成 1.0，免得出现「1024.0 KB」。
        if unit < sizeUnits.count - 1, Double(oneDecimal(value)) ?? 0 >= 1024 {
            value /= 1024
            unit += 1
        }
        return "\(oneDecimal(value)) \(sizeUnits[unit])"
    }

    /// dateTime 把服务器给的 ISO 时间写成读者所在时区的「2026-11-06 09:05」，精确到分钟。
    /// 读不懂的原样交回，不写 NaN。
    public static func dateTime(_ iso: String, timeZone: TimeZone = .current) -> String {
        guard let date = DateParsing.iso8601(iso) else { return iso }
        let parts = calendar(in: timeZone).dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d-%02d-%02d %02d:%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }

    /// clock 写一天里的时刻「09:05:59」，精确到秒。
    public static func clock(_ date: Date, timeZone: TimeZone = .current) -> String {
        let parts = calendar(in: timeZone).dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }

    private static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// oneDecimal 写一位小数，口径与 JavaScript 的 `toFixed(1)` 一致：恰好在两个一位小数正中间时按绝对值往上进。
    /// 系统的 `%.1f` 按"银行家舍入"处理 1.25（得 1.2），网页得 1.3；能被二进制精确表示的这种数
    /// 只有 x.25 与 x.75，乘 4 恰为奇整数，单独处理。比 0 略小的负数仍写成 `-0.0`，与 `toFixed` 一样，由调用方决定要不要。
    public static func oneDecimal(_ value: Double) -> String {
        if value < 0 { return "-" + oneDecimal(-value) }
        let quadrupled = value * 4
        // 1e15 以上的数早已没有小数位，也防止转成整数时溢出。
        if quadrupled.isFinite, quadrupled < 1e15, quadrupled == quadrupled.rounded(), Int(quadrupled) % 2 != 0 {
            let tenths = Int((value * 10).rounded(.up))
            return "\(tenths / 10).\(tenths % 10)"
        }
        return String(format: "%.1f", value)
    }

    /// toFixed 与 JavaScript 的 `toFixed(digits)` 写出同一串：两者都按二进制数的精确小数展开去取整，
    /// 只有一处不同——数恰好落在两个值正中间时，系统的 `%.2f` 取偶数（0.125 得 `0.12`），`toFixed` 取较大的那个（`0.13`）。
    /// 这种数能被二进制精确表示，所以逐个判定「恰是正中间」：值乘上 2 的 `digits + 1` 次方是奇数。
    /// 不能用「乘上 10 的幂后小数部分是 .5」来判：1.45 的精确值略小于 1.45，乘出来的浮点数却恰是 14.5，按它判会把 `1.4` 写成 `1.5`。
    /// 1e21 以上 `toFixed` 改用指数写法，读数不会到那么大，不去模仿。
    public static func toFixed(_ value: Double, _ digits: Int) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "-Infinity" : "Infinity") }
        if value < 0 { return "-" + toFixed(-value, digits) }
        // 负零不小于零，但系统会写成 `-0.0`；`toFixed` 没有负号。
        let value = value == 0 ? 0 : value
        let doubled = value * pow(2, Double(digits + 1))
        // 1e12 以内乘上 5 的 `digits` 次方仍在 2 的 53 次方之内，下面的整数运算没有误差。
        if doubled < 1e12, doubled == doubled.rounded(.down), doubled.truncatingRemainder(dividingBy: 2) == 1 {
            let scaled = (value * pow(10, Double(digits))).rounded(.up)
            let digitsText = String(Int(scaled))
            guard digits > 0 else { return digitsText }
            let padded = String(repeating: "0", count: max(0, digits + 1 - digitsText.count)) + digitsText
            let point = padded.index(padded.endIndex, offsetBy: -digits)
            return String(padded[..<point]) + "." + String(padded[point...])
        }
        return String(format: "%.\(digits)f", value)
    }

    /// grouped 把一个非负的数写成千分位、`minFraction` 到 `maxFraction` 位小数，与 Web 的 `Intl.NumberFormat('en-US')` 写出同一串字，与设备的语言设置无关。
    /// 舍入也一致：按人看到的十进制数四舍五入（1.005 写成 1.01）。对二进制数直接舍入会因为误差写成 1.00，`toFixed` 就是那样；
    /// 所以先取最短的十进制写法（与 JavaScript 的 `String(number)` 同一串），再按它舍入。符号由调用方处理。
    /// 无穷大与非数字装不进 `Decimal`（舍入时会直接崩溃），这样的数写破折号。
    public static func grouped(_ magnitude: Double, minFraction: Int, maxFraction: Int) -> String {
        guard magnitude.isFinite else { return noFigure }
        var source = Decimal(string: "\(magnitude)", locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(magnitude)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &source, maxFraction, .plain)
        let text = "\(rounded)"
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        var whole = String(parts[0])
        var fraction = parts.count > 1 ? String(parts[1]) : ""
        // 舍入之后末尾的零要去掉，再补到最少的位数。
        while fraction.count > minFraction, fraction.hasSuffix("0") { fraction.removeLast() }
        while fraction.count < minFraction { fraction += "0" }
        var groupedWhole = ""
        for (offset, digit) in whole.reversed().enumerated() {
            if offset > 0, offset % 3 == 0 { groupedWhole.append(",") }
            groupedWhole.append(digit)
        }
        whole = String(groupedWhole.reversed())
        return fraction.isEmpty ? whole : whole + "." + fraction
    }

    private static func dropTrailingZero(_ text: String) -> String {
        text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
