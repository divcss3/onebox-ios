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

    /// load 是「2.29」：平均负载沿用 `uptime` 的两位小数。
    public static func load(_ value: Double) -> String { fixed(value, 2) }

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

    private static let processStates: [String: String] = [
        "running": "运行",
        "sleep": "睡眠",
        "idle": "空闲",
        "blocked": "等待 I/O",
        "stop": "已停止",
        "zombie": "僵尸",
        "wait": "等待",
        "lock": "等锁",
        "system": "内核",
    ]

    /// processState 是进程状态的中文名；系统没告诉我们状态（非 Linux）时是破折号，不认识的状态原样显示。
    public static func processState(_ state: String) -> String {
        if state.isEmpty { return Format.noFigure }
        return processStates[state] ?? state
    }

    /// system 是「debian 12.7」；发行版读不到时退回内核名（「linux」）。
    public static func system(_ host: HostInfo) -> String {
        let named = "\(host.platform) \(host.platformVersion)".trimmingCharacters(in: .whitespacesAndNewlines)
        return named.isEmpty ? host.os : named
    }
}
