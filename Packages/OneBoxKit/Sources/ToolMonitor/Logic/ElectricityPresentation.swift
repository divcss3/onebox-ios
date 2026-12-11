import Foundation
import OneBoxCore

/// Bars 是一张柱图要画的东西。
public struct Bars: Sendable, Equatable {
    /// labels 是横轴上的刻度，要短：「3」「12月」。
    public let labels: [String]
    /// titles 是选中一根柱子时写的标题，写全：「11 月 3 日」「2025 年 12 月」。
    public let titles: [String]
    /// data 与 `labels` 一一对应；没有记录的格子是 nil。
    public let data: [Double?]
    /// highlight 是要突出的一格（今天、当月），没有就是 nil。
    public let highlight: Int?
    /// total 是画出来的各格之和。
    public let total: Double

    static let empty = Bars(labels: [], titles: [], data: [], highlight: nil, total: 0)

    /// hasData 为假时图上写「暂无数据」，而不是画一张只有轴的空图。
    public var hasData: Bool { data.contains { $0 != nil } }
}

/// Electricity 是电量一节的取数、统计与说明，逐条对应 Web 的 `electricity.ts` 与 `constants.ts` 里的电量常量。
public enum Electricity {
    /// statusInterval 是刷新插座状态与功率曲线的间隔：插座最快 5 秒报一次，曲线又是按分钟取平均，再快也看不出差别。
    public static let statusInterval: Duration = .seconds(5)

    /// usageInterval 是每天、每月用电量的刷新间隔：一天里的电量涨得慢，三位小数也要半分钟才见得到一次变化。
    public static let usageInterval: Duration = .seconds(30)

    /// powerSeconds 是功率曲线覆盖的秒数（12 小时），powerStep 是相邻两点的间隔（每分钟一个）；要与后端 meter 的 `powerMinutes` 一致。
    public static let powerSeconds = 12 * 3600
    public static let powerStep = 60

    // MARK: 写法

    /// formatWatts 是「48.2 W」：与 Web 每个页面右上角状态栏的功耗是同一种写法，整数也带一位小数（「48.0 W」）。
    public static func formatWatts(_ watts: Double) -> String {
        guard watts.isFinite else { return Format.noFigure }
        let text = MonitorFormat.fixed(watts, 1)
        // 比 0 略小的负数会写成「-0.0」，读数里没有这种东西。
        return "\(text == "-0.0" ? "0.0" : text) W"
    }

    /// formatKWh 是「0.512 kWh」：固定三位小数，一列数字才对得齐；插座自己累计的精度也是三位。
    public static func formatKWh(_ kwh: Double) -> String {
        kwh.isFinite ? "\(MonitorFormat.fixed(kwh, 3)) kWh" : Format.noFigure
    }

    /// formatMonth 是「2026 年 11 月」；读不懂的原样给回，不编一个出来。
    public static func formatMonth(_ month: String) -> String {
        guard let parsed = parseMonth(month) else { return month }
        return "\(parsed.year) 年 \(parsed.month) 月"
    }

    /// shiftMonth 把月份加减若干个月，仍写成 `YYYY-MM`；读不懂的原样给回。
    public static func shiftMonth(_ month: String, by delta: Int) -> String {
        guard let parsed = parseMonth(month) else { return month }
        let index = parsed.year * 12 + parsed.month - 1 + delta
        // 向下取整的除法：往回退过了公元的起点也不会写出负的月份。
        let year = Int((Double(index) / 12).rounded(.down))
        return String(format: "%04d-%02d", year, index - year * 12 + 1)
    }

    // MARK: 功率曲线

    /// alignPower 把功率点放进横轴的分钟格，没有点的格子是 nil（曲线在那里断开，不拿直线冒充读数）。
    /// 服务器给的 `t` 本就是整分钟，所以按分钟精确对上，格外的点丢弃。
    public static func alignPower(grid: [Int], points: [PowerPoint]) -> [Double?] {
        var byMinute: [Int: Double] = [:]
        for point in points { byMinute[point.t] = point.w }
        return grid.map { byMinute[$0] }
    }

    /// mergePower 把增量并进已有的功率点：同一分钟以新的平均为准（最后那一分钟读第一遍时还没走完），
    /// 并丢掉 `cutoff`（含）之前、已经滑出窗口的。
    public static func mergePower(existing: [PowerPoint], incoming: [PowerPoint], cutoff: Int) -> [PowerPoint] {
        var byMinute: [Int: PowerPoint] = [:]
        for point in existing + incoming where point.t > cutoff { byMinute[point.t] = point }
        return byMinute.values.sorted { $0.t < $1.t }
    }

    // MARK: 柱图

    /// dayBars 画某个月里每天一格。没有记录的日子是 nil 而不是 0：插座没上报时没人知道它用了多少，
    /// 写 0 就成了「一度电都没用」；还没到的日子更是如此。
    public static func dayBars(_ usage: Usage) -> Bars {
        guard let parsed = parseMonth(usage.month) else { return .empty }
        let days = daysIn(year: parsed.year, month: parsed.month)
        var byKey: [String: Double] = [:]
        for row in usage.rows { byKey[row.key] = row.kwh }
        let data = (1...days).map { byKey["\(usage.month)-\(pad($0))"] }
        // 今天落在这个月里才有要突出的一格；往月没有。
        var highlight: Int?
        if usage.today.hasPrefix("\(usage.month)-"), let day = Int(usage.today.suffix(2)), day >= 1, day <= days {
            highlight = day - 1
        }
        return Bars(
            labels: (1...days).map { String($0) },
            titles: (1...days).map { "\(parsed.month) 月 \($0) 日" },
            data: data, highlight: highlight, total: sum(data))
    }

    /// maxMonthBars 只防着服务器给了个离谱的范围时不会算个没完：保留窗口只有 12 个月。
    private static let maxMonthBars = 120

    /// monthBars 画保留窗口里每个月一格，最旧的在左，当月在最右。
    public static func monthBars(_ usage: Usage) -> Bars {
        var months: [String] = []
        if parseMonth(usage.from) != nil, parseMonth(usage.to) != nil {
            var month = usage.from
            while month <= usage.to, months.count < maxMonthBars {
                months.append(month)
                month = shiftMonth(month, by: 1)
            }
        }
        guard !months.isEmpty else { return .empty }
        var byKey: [String: Double] = [:]
        for row in usage.rows { byKey[row.key] = row.kwh }
        let data = months.map { byKey[$0] }
        return Bars(
            labels: months.map { "\(Int($0.dropFirst(5)) ?? 0)月" },
            titles: months.map(formatMonth),
            data: data, highlight: months.count - 1, total: sum(data))
    }

    // MARK: 说明

    /// describeMeter 用一句话说清接收口和插座此刻的状态；没开、开不起来、在等、已连、已断是五种不同的情形。
    public static func describeMeter(_ status: MeterStatus) -> StatusNote {
        if !status.listening {
            // 没开是默认状态，不是故障；开不起来才是：原因由服务器给，端口被占用、地址写错各有各的说法。
            if !status.listenError.isEmpty { return StatusNote(tone: .error, text: status.listenError) }
            return StatusNote(tone: .idle, text: MeterMessages.listeningOff)
        }
        let reading = status.reading
        if status.clients > 0 {
            guard let reading else { return StatusNote(tone: .ok, text: MeterMessages.connectedWaiting) }
            return StatusNote(tone: .ok, text: MeterMessages.connected(ago: MonitorFormat.ago(reading.age)))
        }
        guard let reading else {
            return StatusNote(tone: .idle, text: MeterMessages.waitingToConnect(address: status.address))
        }
        return StatusNote(tone: .warn, text: MeterMessages.disconnected(ago: MonitorFormat.ago(reading.age)))
    }

    /// describeElectrical 是「电压 226.1 V · 电流 0.215 A」：只写插座报了的，都没报就是空串。写法与服务器给状态栏的补充说明一致。
    public static func describeElectrical(_ reading: MeterReading) -> String {
        var parts: [String] = []
        if let voltage = reading.voltage { parts.append(MeterMessages.voltage(MonitorFormat.fixed(voltage, 1))) }
        if let current = reading.current { parts.append(MeterMessages.current(MonitorFormat.fixed(current, 3))) }
        return parts.joined(separator: " · ")
    }

    // MARK: 内部

    private static func parseMonth(_ text: String) -> (year: Int, month: Int)? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 2,
            parts[0].allSatisfy(isASCIIDigit), parts[1].allSatisfy(isASCIIDigit),
            let year = Int(parts[0]), let month = Int(parts[1]), (1...12).contains(month)
        else { return nil }
        return (year, month)
    }

    /// 只认 ASCII 数字：`Character.isNumber` 会把全角数字之类也算进去，与 Web 的 `\d` 不同。
    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func pad(_ value: Int) -> String { String(format: "%02d", value) }

    /// 公历的月长；二月看闰年。自己算而不用 `Calendar`：不受时区与夏令时影响。
    private static func daysIn(year: Int, month: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    /// 先放大再取整：0.1 + 0.2 之类的二进制小数尾巴不该出现在合计里。取整与 JavaScript 的 `Math.round` 一致（恰在正中间往大的取）。
    private static func sum(_ data: [Double?]) -> Double {
        let total = data.reduce(0.0) { $0 + ($1 ?? 0) }
        return (total * 1000 + 0.5).rounded(.down) / 1000
    }
}
