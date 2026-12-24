import Foundation
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `EnvironmentSection.test.ts` 里摘要、说明与页脚的文字。
struct EnvironmentPresentationTests {
    @Test("摘要三格：功率与今日用电量、机箱温度与传感器年龄、湿度与所处范围")
    func summary() {
        let summary = EnvironmentPresentation.summary(status: makeMeterStatus(), caseReading: sampleCaseReading)
        #expect(summary.power == "48.2 W")
        #expect(summary.powerSub == "今日 0.512 kWh")
        #expect(summary.powerTone == .ok)
        #expect(summary.temperature == "31.4 °C")
        #expect(summary.temperatureSub == "传感器 · 刚刚")
        #expect(summary.humidity == "45.2%")
        #expect(summary.humiditySub == "正常范围")
    }

    @Test("插座从没报过、传感器没有读数时写破折号与占位说明")
    func summaryWithoutReadings() {
        let summary = EnvironmentPresentation.summary(
            status: makeMeterStatus(reading: nil, clients: 0), caseReading: nil)
        #expect(summary.power == "—")
        #expect(summary.powerSub == "今日 0.512 kWh")
        #expect(summary.temperature == "—")
        #expect(summary.temperatureSub == "传感器")
        #expect(summary.humidity == "—")
        #expect(summary.humiditySub == "机箱内")
    }

    @Test("湿度范围：三十以下是偏干，七十以上是偏湿")
    func humidityRange() {
        #expect(CasePresentation.describeHumidity(29.9) == "偏干")
        #expect(CasePresentation.describeHumidity(30) == "正常范围")
        #expect(CasePresentation.describeHumidity(70) == "正常范围")
        #expect(CasePresentation.describeHumidity(70.1) == "偏湿")
        #expect(CasePresentation.describeHumidity(.nan) == "—")
    }

    @Test("插座正常连着时没有状态行，没开、断开或出错才有")
    func meterNotes() {
        #expect(EnvironmentPresentation.shownMeterNote(nil) == nil)
        #expect(EnvironmentPresentation.shownMeterNote(makeMeterStatus()) == nil)
        let off = makeMeterStatus(listening: false, address: "", reading: nil, clients: 0)
        #expect(EnvironmentPresentation.shownMeterNote(off)?.tone == .idle)
        let disabled = makeMeterStatus(clients: 0)
        #expect(EnvironmentPresentation.shownMeterNote(disabled)?.tone == .warn)
        #expect(EnvironmentPresentation.shownMeterNote(disabled)?.text == "插座已断开 · 最后一次上报：刚刚")
    }

    @Test("功率页脚：电压电流与本月用电量")
    func powerFooter() {
        #expect(EnvironmentPresentation.electrical(sampleMeterReading) == "电压 226.1 V · 电流 0.215 A")
        #expect(EnvironmentPresentation.electrical(nil) == "—")
        #expect(
            EnvironmentPresentation.electrical(
                MeterReading(power: 10, voltage: nil, current: nil, energy: nil, age: 1)) == "—")
        #expect(EnvironmentPresentation.monthTotal(makeMeterStatus()) == "12.345 kWh")
        #expect(EnvironmentPresentation.monthTotal(nil) == "—")
    }

    @Test("用电量页脚的说明：按日写哪个月，按月写最近十二个月")
    func usageCaptions() {
        #expect(EnvironmentPresentation.usageCaption(by: .day, shownMonth: "2026-11") == "2026 年 11 月 合计用电")
        #expect(EnvironmentPresentation.usageCaption(by: .month, shownMonth: "2026-11") == "最近 12 个月合计用电")
    }
}
