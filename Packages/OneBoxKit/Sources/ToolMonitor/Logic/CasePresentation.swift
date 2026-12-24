import Foundation
import OneBoxCore

/// CaseKey 是机箱曲线上可以画的两个量，与 `CasePoint` 除 `t` 外的字段一一对应。
public enum CaseKey: Sendable, CaseIterable, Equatable {
    case temperature, humidity
}

/// CasePresentation 是机箱温湿度的取数与说明，逐条对应 Web 的 `caseTemperature.ts` 与 `constants.ts` 里的机箱常量。
public enum CasePresentation {
    /// refreshInterval 是机箱区刷新的间隔：传感器十秒读一次，曲线又是 5 分钟、15 分钟一格，再快只是白白多传一份曲线。
    public static let refreshInterval: Duration = .seconds(15)

    /// staleAfter 是最新读数旧到这个秒数就提示「没有新读数」：服务器读传感器的循环卡住了（它每十秒读一次，正常时读数不会这么旧）。
    public static let staleAfter = 60.0

    /// seconds 是各范围覆盖的秒数，横轴的格数 = 秒数 / 服务器回的步长。要与后端 `caseRanges` 的窗口一致。
    public static func seconds(_ range: CaseRange) -> Int {
        switch range {
        case .day: 86_400
        case .threeDays: 259_200
        }
    }

    /// window 是图的标题里写明的看了多久。
    public static func window(_ range: CaseRange) -> String {
        switch range {
        case .day: CaseMessages.windowDay
        case .threeDays: CaseMessages.windowThreeDays
        }
    }

    /// label 是范围切换器上的字。
    public static func label(_ range: CaseRange) -> String {
        switch range {
        case .day: CaseMessages.rangeDay
        case .threeDays: CaseMessages.rangeThreeDays
        }
    }

    /// momentRange 决定横轴的时刻按监控页已有的哪个范围来写：24 小时只写时分；3 天跨好几天，同一个钟点会重复出现，
    /// 所以要带日期，与监控页的 7 天是同一种写法。
    public static func momentRange(_ range: CaseRange) -> HistoryRange {
        switch range {
        case .day: .day
        case .threeDays: .week
        }
    }

    /// align 把点放进横轴的格子：服务器和页面都把时间对齐到步长的整数倍，所以 `t` 与格子的时间精确对上；
    /// 没有点的格子是 nil（曲线在那里断开，不拿直线冒充读数），格外的点丢弃。
    public static func align(grid: [Int], points: [CasePoint], key: CaseKey) -> [Double?] {
        var byTime: [Int: Double] = [:]
        for point in points {
            byTime[point.t] = key == .temperature ? point.temp : point.rh
        }
        return grid.map { byTime[$0] }
    }

    /// describeHumidity 是机箱里的相对湿度落在什么范围：只用来写摘要里的一小行说明。
    public static func describeHumidity(_ humidity: Double) -> String {
        guard humidity.isFinite else { return Format.noFigure }
        if humidity < 30 { return "偏干" }
        if humidity > 70 { return "偏湿" }
        return "正常范围"
    }

    /// describeReading 是「31.4 °C · 湿度 45.2% · 刚刚」：此刻的读数，以及它是多久之前读到的。
    public static func describeReading(_ reading: CaseReading) -> String {
        let temperature = MonitorFormat.temperature(reading.temperature)
        let humidity = MonitorFormat.percent(reading.humidity)
        return "\(temperature) · 湿度 \(humidity) · \(MonitorFormat.ago(reading.age))"
    }

    /// describe 用一句话说清传感器此刻的状态；一切正常时没有话可说（返回 nil），数字本身就是答案。
    /// 没接上是出厂的样子（硬件可能还在焊），所以不用警报的口气；读不出来才用。
    /// 状态按字符串收，不认识的状态当作正常对待（与 Web 一致）：只看读数是不是越来越旧。
    public static func describe(_ history: CaseHistory) -> StatusNote? {
        let sensor = history.sensor
        let reading = history.reading
        switch sensor.state {
        case "searching", "absent":
            return StatusNote(tone: .idle, text: sensor.message)
        case "error":
            let text = reading.map { CaseMessages.lastReading(message: sensor.message, ago: MonitorFormat.ago($0.age)) }
            return StatusNote(tone: .error, text: text ?? sensor.message)
        default:
            break
        }
        // 服务器说一切正常，读数却越来越旧：读传感器的循环卡住了，它自己不会再改口。
        if let reading, reading.age >= staleAfter {
            return StatusNote(tone: .warn, text: CaseMessages.stale(duration: Format.duration(reading.age)))
        }
        return nil
    }
}
