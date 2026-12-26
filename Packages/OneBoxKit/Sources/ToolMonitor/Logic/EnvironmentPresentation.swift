import Foundation
import OneBoxCore

/// EnvironmentTab 是「环境与能耗」卡片里的三页，与 Web 的 `EnvironmentSection.vue` 一致。
public enum EnvironmentTab: String, CaseIterable, Sendable, Identifiable, Hashable {
    case power, energy, temp

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .power: MonitorMessages.envPowerTab
        case .energy: MonitorMessages.envEnergyTab
        case .temp: MonitorMessages.envTempTab
        }
    }
}

/// EnvironmentSummary 是「环境与能耗」最上面三格摘要要写的字与功率那格的圆点语气。
public struct EnvironmentSummary: Equatable, Sendable {
    public let power: String
    public let powerSub: String
    public let powerTone: NoteTone
    public let temperature: String
    public let temperatureSub: String
    public let humidity: String
    public let humiditySub: String
}

/// WindowsMeterSummary 是 Windows 主机下三格摘要（实时功率、今日用电、本月用电）要写的字。
public struct WindowsMeterSummary: Equatable, Sendable {
    public let power: String
    public let powerSub: String
    public let powerTone: NoteTone
    public let today: String
    public let month: String
}

/// EnvironmentPresentation 把插座与机箱的读数整理成「环境与能耗」上要写的字，逐条对应 Web 的 `EnvironmentSection.vue`。
public enum EnvironmentPresentation {
    public static func summary(status: MeterStatus?, caseReading: CaseReading?) -> EnvironmentSummary {
        let reading = status?.reading
        let power = reading.map { Electricity.formatWatts($0.power) } ?? Format.noFigure
        let today = status.map { Electricity.formatKWh($0.todayKWh) } ?? Format.noFigure
        let powerTone = status.map { Electricity.describeMeter($0).tone } ?? .idle
        let temperature = caseReading.map { MonitorFormat.temperature($0.temperature) } ?? Format.noFigure
        let temperatureSub =
            caseReading.map { MonitorMessages.envSensorAgo(MonitorFormat.ago($0.age)) }
            ?? MonitorMessages.envSensor
        let humidity = caseReading.map { MonitorFormat.percent($0.humidity) } ?? Format.noFigure
        let humiditySub =
            caseReading.map { CasePresentation.describeHumidity($0.humidity) }
            ?? MonitorMessages.envInside
        return EnvironmentSummary(
            power: power, powerSub: MonitorMessages.envToday(today), powerTone: powerTone,
            temperature: temperature, temperatureSub: temperatureSub,
            humidity: humidity, humiditySub: humiditySub)
    }

    /// windowsSummary 是 Windows 主机的三格：实时功率（副标题今日用电）、今日用电与本月用电。
    public static func windowsSummary(status: MeterStatus?) -> WindowsMeterSummary {
        let reading = status?.reading
        let power = reading.map { Electricity.formatWatts($0.power) } ?? Format.noFigure
        let today = status.map { Electricity.formatKWh($0.todayKWh) } ?? Format.noFigure
        let month = status.map { Electricity.formatKWh($0.monthKWh) } ?? Format.noFigure
        let powerTone = status.map { Electricity.describeMeter($0).tone } ?? .idle
        return WindowsMeterSummary(
            power: power, powerSub: MonitorMessages.envToday(today), powerTone: powerTone, today: today,
            month: month)
    }

    /// shownMeterNote 是摘要下面要写的一行插座状态：插座正常连着时数字本身就是答案，只有没开、断开或出错才补一行说明。
    public static func shownMeterNote(_ status: MeterStatus?) -> StatusNote? {
        guard let status else { return nil }
        let note = Electricity.describeMeter(status)
        return note.tone == .ok ? nil : note
    }

    /// electrical 是功率页图下方左边的「电压 … · 电流 …」；没有读数或两项都没报时写破折号。
    public static func electrical(_ reading: MeterReading?) -> String {
        guard let reading else { return Format.noFigure }
        let text = Electricity.describeElectrical(reading)
        return text.isEmpty ? Format.noFigure : text
    }

    /// monthTotal 是功率页图下方右边的本月用电量。
    public static func monthTotal(_ status: MeterStatus?) -> String {
        status.map { Electricity.formatKWh($0.monthKWh) } ?? Format.noFigure
    }

    /// usageCaption 是用电量柱图下方左边的范围说明。
    public static func usageCaption(by: UsageBy, shownMonth: String) -> String {
        by == .day
            ? "\(Electricity.formatMonth(shownMonth)) 合计用电"
            : "最近 12 个月合计用电"
    }

    /// powerSummary 是功率曲线给读屏软件的一句话。
    public static func powerSummary(realtime: String, peak: String) -> String {
        MonitorMessages.envPowerSummary(realtime: realtime, peak: peak)
    }

    /// tempSummary 是机箱温湿度图给读屏软件的一句话。
    public static func tempSummary(temperature: String, humidity: String) -> String {
        MonitorMessages.envTempSummary(temperature: temperature, humidity: humidity)
    }
}
