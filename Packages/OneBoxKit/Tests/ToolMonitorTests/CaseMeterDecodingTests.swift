import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// 夹具 JSON 的形状抄自后端的 `casetemp.go`、`casestore.go` 与 `meter/module.go`、`store.go`；
/// 这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct CaseMeterDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func decode<Value: Decodable>(_ type: Value.Type, _ name: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "monitor/\(name)").data
    }

    private func decode<Value: Decodable>(_ type: Value.Type, json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    // MARK: 机箱

    @Test("机箱 24 小时：范围、步长、传感器、最新读数与曲线的每个字段都解出来")
    func caseDay() throws {
        let history = try decode(CaseHistory.self, "case.json")
        #expect(history.range == "24h")
        #expect(history.step == 300)
        #expect(history.now == 1_796_695_200)
        #expect(history.sensor == CaseSensor(state: "ok", message: ""))
        #expect(history.reading == CaseReading(temperature: 31.4, humidity: 45.2, age: 3))
        // 288 格里夹具故意缺了一个钟头（12 格）：曲线要在那里断开。
        #expect(history.points.count == 276)
        let last = try #require(history.points.last)
        #expect(last == CasePoint(t: 1_796_695_200, temp: 31.4, rh: 45.2))
        let first = try #require(history.points.first)
        #expect(first.t == 1_796_695_200 - 287 * 300)
    }

    @Test("机箱 3 天：步长 900，格数同样是 288")
    func caseThreeDays() throws {
        let history = try decode(CaseHistory.self, "case-3d.json")
        #expect(history.range == "3d")
        #expect(history.step == 900)
        #expect(history.points.count == 264)
        #expect(history.points.first?.t == 1_796_695_200 - 287 * 900)
    }

    @Test("没有传感器：状态 absent、没有读数、没有点，读数是 JSON 的 null")
    func caseAbsent() throws {
        let history = try decode(CaseHistory.self, "case-absent.json")
        #expect(history.sensor.state == "absent")
        #expect(history.sensor.message == "没有找到 CP2112：USB 还没插上，或系统没有加载 hid-cp2112 驱动")
        #expect(history.reading == nil)
        #expect(history.points.isEmpty)
    }

    @Test("机箱的两个范围名与接口的取值一一对应")
    func caseRanges() {
        #expect(CaseRange(rawValue: "24h") == .day)
        #expect(CaseRange(rawValue: "3d") == .threeDays)
        #expect(CaseRange(rawValue: "7d") == nil)
    }

    @Test("传感器出了新状态也解得出来：状态按字符串收")
    func caseUnknownState() throws {
        let sensor = try decode(CaseSensor.self, json: #"{"state":"calibrating","message":"校准中"}"#)
        #expect(sensor.state == "calibrating")
    }

    // MARK: 插座状态

    @Test("插座状态：监听、地址、连接数、最新读数与今日、本月电量的每个字段都解出来")
    func meterStatus() throws {
        let status = try decode(MeterStatus.self, "meter-status.json")
        #expect(status.listening)
        #expect(status.address == "0.0.0.0:1883")
        #expect(status.listenError.isEmpty)
        #expect(status.clients == 1)
        #expect(status.reading == MeterReading(power: 48.2, voltage: 226.1, current: 0.215, energy: 123.456, age: 3))
        #expect(status.today == "2026-12-08")
        #expect(status.todayKWh == 0.512)
        #expect(status.monthKWh == 3.672)
    }

    @Test("没开接收：没有监听、没有读数，读数是 JSON 的 null")
    func meterOff() throws {
        let status = try decode(MeterStatus.self, "meter-status-off.json")
        #expect(!status.listening)
        #expect(status.address.isEmpty)
        #expect(status.clients == 0)
        #expect(status.reading == nil)
        #expect(status.todayKWh == 0)
        #expect(status.monthKWh == 0)
    }

    @Test("设了地址却开不起来：原因在 listen_error 里")
    func meterListenError() throws {
        let status = try decode(
            MeterStatus.self,
            json: """
                {"listening":false,"address":"","listen_error":"无法监听 0.0.0.0:1883：端口被占用","clients":0,
                "reading":null,"today":"2026-12-08","today_kwh":0,"month_kwh":0}
                """)
        #expect(status.listenError == "无法监听 0.0.0.0:1883：端口被占用")
    }

    @Test("插座没报的电压、电流与累计电量是 null，解成 nil")
    func meterReadingWithNulls() throws {
        let reading = try decode(
            MeterReading.self, json: #"{"power":40,"voltage":null,"current":null,"energy":null,"age":12}"#)
        #expect(reading == MeterReading(power: 40, voltage: nil, current: nil, energy: nil, age: 12))
    }

    // MARK: 功率曲线

    @Test("功率曲线：步长、此刻与每个点，缺的那一段不补")
    func meterPower() throws {
        let history = try decode(PowerHistory.self, "meter-power.json")
        #expect(history.step == 60)
        #expect(history.now == 1_796_695_200)
        // 720 分钟里夹具故意缺了 15 分钟。
        #expect(history.points.count == 705)
        #expect(history.points.last == PowerPoint(t: 1_796_695_200, w: 48.2))
        #expect(history.points.first?.t == 1_796_695_200 - 719 * 60)
    }

    @Test("功率曲线可以是空的")
    func meterPowerEmpty() throws {
        let history = try decode(PowerHistory.self, "meter-power-empty.json")
        #expect(history.points.isEmpty)
    }

    // MARK: 用电量

    @Test("按日的用电量：口径、月份、能看的范围、今天与每一行")
    func usageByDay() throws {
        let usage = try decode(Usage.self, "meter-usage-day.json")
        #expect(usage.by == "day")
        #expect(usage.month == "2026-12")
        #expect(usage.from == "2026-01")
        #expect(usage.to == "2026-12")
        #expect(usage.today == "2026-12-08")
        #expect(usage.rows.count == 7)
        #expect(usage.rows.first == UsageRow(key: "2026-12-01", kwh: 0.43))
        #expect(usage.rows.last == UsageRow(key: "2026-12-08", kwh: 0.512))
    }

    @Test("按月的用电量：没有「哪个月」，月份是空串")
    func usageByMonth() throws {
        let usage = try decode(Usage.self, "meter-usage-month.json")
        #expect(usage.by == "month")
        #expect(usage.month.isEmpty)
        #expect(usage.rows.count == 9)
        #expect(usage.rows.first?.key == "2026-04")
        #expect(usage.rows.last == UsageRow(key: "2026-12", kwh: 3.672))
    }

    @Test("上个月的按日用电量：缺的三天不出现")
    func usagePreviousMonth() throws {
        let usage = try decode(Usage.self, "meter-usage-day-2026-11.json")
        #expect(usage.month == "2026-11")
        #expect(usage.rows.count == 27)
        #expect(!usage.rows.contains { $0.key == "2026-11-09" })
    }

    @Test("没有任何记录时 rows 是空数组")
    func usageEmpty() throws {
        #expect(try decode(Usage.self, "meter-usage-empty.json").rows.isEmpty)
        #expect(try decode(Usage.self, "meter-usage-month-empty.json").rows.isEmpty)
    }

    @Test("两个口径名与接口的取值一一对应")
    func usageBy() {
        #expect(UsageBy(rawValue: "day") == .day)
        #expect(UsageBy(rawValue: "month") == .month)
        #expect(UsageBy(rawValue: "year") == nil)
    }
}
