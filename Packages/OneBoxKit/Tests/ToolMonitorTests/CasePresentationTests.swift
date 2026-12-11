import Foundation
import Testing

@testable import ToolMonitor

/// 逐条翻译 Web 的 `caseTemperature.test.ts`：两个客户端对同一份读数该说同一句话。
struct CasePresentationTests {
    // MARK: 范围

    @Test("横轴的时刻：24 小时只写时分，3 天要带日期，同一个钟点会重复出现")
    func momentRange() {
        #expect(CasePresentation.momentRange(.day) == .day)
        #expect(CasePresentation.momentRange(.threeDays) == .week)
    }

    @Test("两个范围覆盖的秒数、标题里的时长与切换器上的字，与 Web 的常量一致")
    func rangeConstants() {
        #expect(CasePresentation.seconds(.day) == 86_400)
        #expect(CasePresentation.seconds(.threeDays) == 259_200)
        #expect(CasePresentation.window(.day) == "最近 24 小时")
        #expect(CasePresentation.window(.threeDays) == "最近 3 天")
        #expect(CasePresentation.label(.day) == "24 小时")
        #expect(CasePresentation.label(.threeDays) == "3 天")
        #expect(CaseRange.allCases.map(\.rawValue) == ["24h", "3d"])
    }

    @Test("刷新间隔与过期门槛是 Web 的 15 秒与 60 秒")
    func refreshConstants() {
        #expect(CasePresentation.refreshInterval == .seconds(15))
        #expect(CasePresentation.staleAfter == 60)
    }

    // MARK: 对齐

    private let points = [CasePoint(t: 300, temp: 30, rh: 40), CasePoint(t: 900, temp: 31, rh: 42)]

    @Test("每个点放进自己时间的格子，别处留空")
    func alignLeavesHoles() {
        #expect(
            CasePresentation.align(grid: [0, 300, 600, 900], points: points, key: .temperature) == [nil, 30, nil, 31])
    }

    @Test("要哪个量就读哪个量")
    func alignReadsTheAskedKey() {
        #expect(CasePresentation.align(grid: [300, 600, 900], points: points, key: .humidity) == [40, nil, 42])
    }

    @Test("格外的点丢掉，不往格子里硬塞")
    func alignDropsOutsiders() {
        #expect(CasePresentation.align(grid: [600, 900], points: points, key: .temperature) == [nil, 31])
    }

    @Test("格子是空的就什么也没有")
    func alignEmptyGrid() {
        #expect(CasePresentation.align(grid: [], points: points, key: .temperature).isEmpty)
    }

    @Test("恰好为 0 的读数是读数，不是空洞")
    func alignKeepsZero() {
        #expect(CasePresentation.align(grid: [0], points: [CasePoint(t: 0, temp: 0, rh: 0)], key: .temperature) == [0])
    }

    @Test("时间不是格子整数倍的点不会吸附到邻格：服务器与页面都对齐到步长，对不上说明点是错的")
    func alignIsExact() {
        #expect(
            CasePresentation.align(grid: [300, 600], points: [CasePoint(t: 310, temp: 30, rh: 40)], key: .temperature)
                == [nil, nil])
    }

    // MARK: 说明

    @Test("此刻的读数：温度、湿度，以及多久之前读到的")
    func describeReading() {
        #expect(
            CasePresentation.describeReading(CaseReading(temperature: 31.4, humidity: 45.2, age: 3))
                == "31.4 °C · 湿度 45.2% · 刚刚")
        #expect(
            CasePresentation.describeReading(CaseReading(temperature: 31.4, humidity: 45.2, age: 125))
                == "31.4 °C · 湿度 45.2% · 2 分钟 5 秒前")
    }

    @Test("传感器正常时没有话可说：数字本身就是答案")
    func saysNothingWhileWorking() {
        #expect(CasePresentation.describe(makeCaseHistory()) == nil)
    }

    @Test("服务器还没找过传感器时平静地说在找")
    func searching() {
        let note = CasePresentation.describe(
            makeCaseHistory(sensor: CaseSensor(state: "searching", message: "正在查找机箱传感器…"), reading: nil))
        #expect(note == StatusNote(tone: .idle, text: "正在查找机箱传感器…"))
    }

    @Test("没有传感器用服务器自己的话说，口气平静：出厂就是这个样子")
    func absent() {
        let message = "没有找到 CP2112：USB 还没插上，或系统没有加载 hid-cp2112 驱动"
        let note = CasePresentation.describe(
            makeCaseHistory(sensor: CaseSensor(state: "absent", message: message), reading: nil))
        #expect(note == StatusNote(tone: .idle, text: message))
    }

    @Test("传感器不再回答时拉警报，并说最后一次读数是多久以前的")
    func errorWithReading() {
        let note = CasePresentation.describe(
            makeCaseHistory(
                sensor: CaseSensor(state: "error", message: "读取超时：传感器没有及时回答"),
                reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 125)))
        #expect(note == StatusNote(tone: .error, text: "读取超时：传感器没有及时回答（最后一次读数：2 分钟 5 秒前）"))
    }

    @Test("传感器从没读通过时拉警报，没有最后一次读数可说")
    func errorWithoutReading() {
        let note = CasePresentation.describe(
            makeCaseHistory(sensor: CaseSensor(state: "error", message: "没有权限打开 I²C 设备文件"), reading: nil))
        #expect(note == StatusNote(tone: .error, text: "没有权限打开 I²C 设备文件"))
    }

    @Test("服务器说一切正常、却整整一分钟没有新读数：读传感器的循环卡住了")
    func staleReading() {
        let note = CasePresentation.describe(
            makeCaseHistory(reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 60)))
        #expect(note?.tone == .warn)
        #expect(note?.text == "已有 1 分钟没有读到新数据，下面的读数可能已经过期。")
    }

    @Test("59 秒不提醒：服务器每十秒读一次")
    func notStaleAt59() {
        #expect(
            CasePresentation.describe(makeCaseHistory(reading: CaseReading(temperature: 31.4, humidity: 45.2, age: 59)))
                == nil)
    }

    @Test("不认识的状态按正常对待，只看读数新不新（服务器可能比 App 新）")
    func unknownState() {
        let unknown = CaseSensor(state: "calibrating", message: "校准中")
        #expect(CasePresentation.describe(makeCaseHistory(sensor: unknown)) == nil)
        let old = CaseReading(temperature: 31.4, humidity: 45.2, age: 90)
        #expect(CasePresentation.describe(makeCaseHistory(sensor: unknown, reading: old))?.tone == .warn)
    }
}
