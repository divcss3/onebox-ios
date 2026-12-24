import Foundation
import OneBoxCore

/// MonitorFormat 是监控页上数字与时刻的写法，口径逐条对应 Web 的 `format.ts`：两个客户端对同一个读数该写出同一串字。
public enum MonitorFormat {
    /// fixed 是 `Format.toFixed`：监控页的读数都按 JavaScript 的 `toFixed` 写。
    public static func fixed(_ value: Double, _ digits: Int) -> String { Format.toFixed(value, digits) }

    /// rate 是「1.5 MB/s」：字节数的写法后面加每秒；读不到是破折号。
    public static func rate(_ bytesPerSecond: Double) -> String {
        let size = Format.size(bytesPerSecond)
        return size == Format.noFigure ? size : "\(size)/s"
    }

    /// percent 是「33.0%」。
    public static func percent(_ value: Double) -> String {
        value.isFinite ? "\(fixed(value, 1))%" : Format.noFigure
    }

    /// temperature 是「47.3 °C」。
    public static func temperature(_ celsius: Double) -> String { "\(fixed(celsius, 1)) °C" }

    /// ago 是「刚刚」「3 分钟 5 秒前」：5 秒内的差别没有意义，写「0 秒前」反而像是出了错。
    public static func ago(_ seconds: Double) -> String {
        seconds < 5 ? "刚刚" : "\(Format.duration(seconds))前"
    }

    /// moment 是横轴与提示里的时刻，按读者所在时区取。精度跟着范围走：实时与 1 小时的点间隔不到一分钟，所以带秒；
    /// 24 小时只到分钟；7 天跨好几天，同一个钟点会重复出现，所以要带日期。
    public static func moment(_ unixSeconds: Int, range: HistoryRange, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents(
            [.month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: Double(unixSeconds)))
        let hourMinute = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        switch range {
        case .live, .hour: return hourMinute + String(format: ":%02d", parts.second ?? 0)
        case .day: return hourMinute
        case .week: return String(format: "%02d-%02d ", parts.month ?? 0, parts.day ?? 0) + hourMinute
        }
    }

    /// sizeRatio 是「3.0 / 8.0 GB」：两个容量同单位时共用一个单位，卡片上的小胶囊才放得下；单位不同或读不懂时分开放。
    public static func sizeRatio(used: Double, total: Double) -> String {
        let a = Format.size(used)
        let b = Format.size(total)
        if a == Format.noFigure || b == Format.noFigure { return "\(a) / \(b)" }
        let parts = a.split(separator: " ")
        guard parts.count > 1 else { return "\(a) / \(b)" }
        let unit = parts[1]
        return b.hasSuffix(" \(unit)") ? "\(parts[0]) / \(b)" : "\(a) / \(b)"
    }

    /// cores 是「4C / 8T」；读不到物理核心数时只写逻辑核心。
    public static func cores(physical: Int, logical: Int) -> String {
        physical > 0 ? "\(physical)C / \(logical)T" : "\(logical)T"
    }

    /// cpuLoad 一眼看出 CPU 此刻在不在忙：卡片底部的小字。
    public static func cpuLoad(_ usage: Double) -> String {
        guard usage.isFinite else { return Format.noFigure }
        if usage < 10 { return MonitorMessages.loadIdle }
        if usage < 50 { return MonitorMessages.loadNormal }
        if usage < 80 { return MonitorMessages.loadBusy }
        return MonitorMessages.loadHeavy
    }

    /// system 是「debian 12.7」；发行版读不到时退回内核名（「linux」）。
    public static func system(_ host: HostInfo) -> String {
        let named = "\(host.platform) \(host.platformVersion)".trimmingCharacters(in: .whitespacesAndNewlines)
        return named.isEmpty ? host.os : named
    }
}
