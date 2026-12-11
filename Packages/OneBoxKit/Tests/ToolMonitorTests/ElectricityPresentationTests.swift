import Foundation
import Testing

@testable import ToolMonitor

/// 逐条翻译 Web 的 `electricity.test.ts`：两个客户端对同一份电量该写出同一串字、画出同样的柱子。
struct ElectricityWritingTests {
    @Test("瓦的写法与状态栏一致：整数也带一位小数")
    func watts() {
        #expect(Electricity.formatWatts(48.2) == "48.2 W")
        #expect(Electricity.formatWatts(48) == "48.0 W")
        #expect(Electricity.formatWatts(0) == "0.0 W")
        #expect(Electricity.formatWatts(1234.56) == "1234.6 W")
    }

    @Test("比 0 略小的负数不写成「-0.0」")
    func negativeZeroWatts() {
        #expect(Electricity.formatWatts(-0.04) == "0.0 W")
        #expect(Electricity.formatWatts(-0.0) == "0.0 W")
    }

    @Test("不是数的读数写破折号")
    func wattsWithoutFigure() {
        #expect(Electricity.formatWatts(.nan) == "—")
        #expect(Electricity.formatWatts(.infinity) == "—")
    }

    @Test("千瓦时固定三位小数，一列数字才对得齐")
    func kWh() {
        #expect(Electricity.formatKWh(0.5123) == "0.512 kWh")
        #expect(Electricity.formatKWh(12) == "12.000 kWh")
        #expect(Electricity.formatKWh(0) == "0.000 kWh")
        #expect(Electricity.formatKWh(.nan) == "—")
    }

    @Test("月份写成读出来的样子")
    func formatMonth() {
        #expect(Electricity.formatMonth("2026-11") == "2026 年 11 月")
        #expect(Electricity.formatMonth("2026-01") == "2026 年 1 月")
    }

    @Test("读不懂的月份原样给回，不编一个出来")
    func formatMonthKeepsWhatItCannotRead() {
        #expect(Electricity.formatMonth("") == "")
        #expect(Electricity.formatMonth("soon") == "soon")
        #expect(Electricity.formatMonth("2026-13") == "2026-13")
        #expect(Electricity.formatMonth("2026-00") == "2026-00")
        #expect(Electricity.formatMonth("2026-1") == "2026-1")
        // 年恰好四位、月恰好两位：多一位少一位都不是 `YYYY-MM`。
        #expect(Electricity.formatMonth("20260-12") == "20260-12")
        #expect(Electricity.formatMonth("026-12") == "026-12")
        #expect(Electricity.formatMonth("2026-011") == "2026-011")
        #expect(Electricity.formatMonth("２０２６-11") == "２０２６-11")
    }

    @Test("按整月加减，跨年向前向后都对")
    func shiftMonth() {
        #expect(Electricity.shiftMonth("2026-11", by: -1) == "2026-10")
        #expect(Electricity.shiftMonth("2026-11", by: 1) == "2026-12")
        #expect(Electricity.shiftMonth("2026-12", by: 1) == "2027-01")
        #expect(Electricity.shiftMonth("2026-01", by: -1) == "2025-12")
        #expect(Electricity.shiftMonth("2026-03", by: -14) == "2025-01")
        #expect(Electricity.shiftMonth("2026-03", by: 0) == "2026-03")
    }

    @Test("读不懂的月份加减后仍原样给回")
    func shiftUnreadableMonth() {
        #expect(Electricity.shiftMonth("soon", by: 1) == "soon")
    }
}

struct PowerCurveTests {
    private let grid = [600, 660, 720, 780]

    @Test("每个读数放进它所在的分钟，别处留空")
    func alignPlacesMinutes() {
        let points = [PowerPoint(t: 660, w: 40), PowerPoint(t: 780, w: 42.5)]
        #expect(Electricity.alignPower(grid: grid, points: points) == [nil, 40, nil, 42.5])
    }

    @Test("格外的点早的晚的都丢掉")
    func alignDropsOutsiders() {
        let points = [PowerPoint(t: 540, w: 1), PowerPoint(t: 600, w: 2), PowerPoint(t: 840, w: 3)]
        #expect(Electricity.alignPower(grid: grid, points: points) == [2, nil, nil, nil])
    }

    @Test("0 瓦也是读数：插座开着但空闲，不等于没有读数")
    func alignKeepsZero() {
        #expect(Electricity.alignPower(grid: grid, points: [PowerPoint(t: 600, w: 0)]) == [0, nil, nil, nil])
    }

    private let existing = [PowerPoint(t: 600, w: 10), PowerPoint(t: 660, w: 20), PowerPoint(t: 720, w: 30)]

    @Test("更新的分钟接在后面")
    func mergeAppends() {
        let merged = Electricity.mergePower(existing: existing, incoming: [PowerPoint(t: 780, w: 40)], cutoff: 0)
        #expect(merged == existing + [PowerPoint(t: 780, w: 40)])
    }

    @Test("最后那一分钟以新的平均为准：它第一次读到时还没走完")
    func mergeReplacesLastMinute() {
        let merged = Electricity.mergePower(
            existing: existing, incoming: [PowerPoint(t: 720, w: 35), PowerPoint(t: 780, w: 40)], cutoff: 0)
        #expect(
            merged == [
                PowerPoint(t: 600, w: 10), PowerPoint(t: 660, w: 20), PowerPoint(t: 720, w: 35),
                PowerPoint(t: 780, w: 40),
            ])
    }

    @Test("滑出窗口的分钟放掉，分界那一分钟本身也算")
    func mergeDropsOldMinutes() {
        let merged = Electricity.mergePower(existing: existing, incoming: [PowerPoint(t: 780, w: 40)], cutoff: 600)
        #expect(merged == [PowerPoint(t: 660, w: 20), PowerPoint(t: 720, w: 30), PowerPoint(t: 780, w: 40)])
    }

    @Test("不管以什么顺序到达，分钟都按先后排好")
    func mergeSorts() {
        let merged = Electricity.mergePower(
            existing: [], incoming: [PowerPoint(t: 720, w: 3), PowerPoint(t: 600, w: 1), PowerPoint(t: 660, w: 2)],
            cutoff: 0)
        #expect(merged.map(\.t) == [600, 660, 720])
    }

    @Test("什么都没有新增时，合并的结果与原来相等：页面据此判断不必重画")
    func mergeWithNothingNewIsEqual() {
        #expect(Electricity.mergePower(existing: existing, incoming: [], cutoff: 0) == existing)
        #expect(
            Electricity.mergePower(existing: existing, incoming: [PowerPoint(t: 720, w: 30)], cutoff: 0) == existing)
    }
}

struct UsageBarsTests {
    private let november = makeUsage(
        month: "2026-11", today: "2026-11-27",
        rows: [
            UsageRow(key: "2026-11-01", kwh: 1.25), UsageRow(key: "2026-11-03", kwh: 0.5),
            UsageRow(key: "2026-11-27", kwh: 0.125),
        ])

    @Test("每天一根柱子，从 1 号数起")
    func dayBarCount() {
        let bars = Electricity.dayBars(november)
        #expect(bars.labels.count == 30)
        #expect(Array(bars.labels.prefix(3)) == ["1", "2", "3"])
        #expect(bars.labels.last == "30")
        #expect(bars.titles[2] == "11 月 3 日")
        #expect(bars.titles.count == 30)
        #expect(bars.data.count == 30)
    }

    @Test("没有记录的日子是空的，不是 0：插座没报时没人知道它干了什么")
    func missingDaysAreHoles() {
        let bars = Electricity.dayBars(november)
        #expect(bars.data[0] == 1.25)
        #expect(bars.data[1] == nil)
        #expect(bars.data[2] == 0.5)
        #expect(bars.data[26] == 0.125)
        #expect(bars.data[27] == nil)
    }

    @Test("当月标出今天，往月什么也不标")
    func highlightToday() {
        #expect(Electricity.dayBars(november).highlight == 26)
        #expect(Electricity.dayBars(makeUsage(month: "2026-10", today: "2026-11-27", rows: [])).highlight == nil)
    }

    @Test("今天读不懂时不标，也不崩")
    func highlightWithGarbageToday() {
        #expect(Electricity.dayBars(makeUsage(month: "2026-11", today: "2026-11-xx", rows: [])).highlight == nil)
        #expect(Electricity.dayBars(makeUsage(month: "2026-11", today: "2026-11-00", rows: [])).highlight == nil)
        #expect(Electricity.dayBars(makeUsage(month: "2026-11", today: "2026-11-31", rows: [])).highlight == nil)
    }

    @Test("合计没有二进制小数的尾巴")
    func totalHasNoBinaryDust() {
        let bars = Electricity.dayBars(
            makeUsage(
                month: "2026-11", rows: [UsageRow(key: "2026-11-01", kwh: 0.1), UsageRow(key: "2026-11-02", kwh: 0.2)]))
        #expect(bars.total == 0.3)
    }

    @Test("先相加再取整：各行带的位数比页面显示的三位多")
    func totalRoundsAfterAdding() {
        let rows = (1...3).map { UsageRow(key: "2026-11-0\($0)", kwh: 0.0004) }
        #expect(Electricity.dayBars(makeUsage(month: "2026-11", rows: rows)).total == 0.001)
    }

    @Test("每个月多少天都认得，闰年的二月也是")
    func monthLengths() {
        #expect(Electricity.dayBars(makeUsage(month: "2026-02", rows: [])).labels.count == 28)
        #expect(Electricity.dayBars(makeUsage(month: "2028-02", rows: [])).labels.count == 29)
        #expect(Electricity.dayBars(makeUsage(month: "2100-02", rows: [])).labels.count == 28)
        #expect(Electricity.dayBars(makeUsage(month: "2000-02", rows: [])).labels.count == 29)
        #expect(Electricity.dayBars(makeUsage(month: "2026-12", rows: [])).labels.count == 31)
        #expect(Electricity.dayBars(makeUsage(month: "2026-04", rows: [])).labels.count == 30)
    }

    @Test("不属于画着的这个月的记录不理会")
    func ignoresForeignRows() {
        let bars = Electricity.dayBars(
            makeUsage(
                month: "2026-11",
                rows: [UsageRow(key: "2026-10-31", kwh: 9), UsageRow(key: "2026-11-02", kwh: 1)]))
        #expect(bars.data.compactMap { $0 } == [1])
        #expect(bars.total == 1)
    }

    @Test("读不懂的月份什么也不画")
    func unreadableMonthDrawsNothing() {
        let bars = Electricity.dayBars(makeUsage(month: "", rows: []))
        #expect(bars.labels.isEmpty)
        #expect(bars.data.isEmpty)
        #expect(!bars.hasData)
    }

    @Test("只有一天有记录就算有数据；全是空的才写暂无数据")
    func hasData() {
        #expect(Electricity.dayBars(november).hasData)
        #expect(!Electricity.dayBars(makeUsage(month: "2026-11", rows: [])).hasData)
    }

    // MARK: 按月

    private let window = makeUsage(
        by: "month", month: "", from: "2025-12", to: "2026-11", today: "2026-11-27",
        rows: [
            UsageRow(key: "2025-12", kwh: 30.5), UsageRow(key: "2026-02", kwh: 25),
            UsageRow(key: "2026-11", kwh: 12.25),
        ])

    @Test("保留窗口里十二个月各一根，最旧的在左")
    func monthBarsTwelve() {
        let bars = Electricity.monthBars(window)
        #expect(bars.labels == ["12月", "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月"])
        #expect(bars.titles.first == "2025 年 12 月")
        #expect(bars.titles.last == "2026 年 11 月")
    }

    @Test("没有记录的月份是空的")
    func monthHoles() {
        let bars = Electricity.monthBars(window)
        #expect(bars.data[0] == 30.5)
        #expect(bars.data[1] == nil)
        #expect(bars.data[2] == 25)
        #expect(bars.data[11] == 12.25)
    }

    @Test("当月是最后一根，被标出来")
    func monthHighlight() {
        #expect(Electricity.monthBars(window).highlight == 11)
    }

    @Test("各月相加")
    func monthTotal() {
        #expect(Electricity.monthBars(window).total == 67.75)
    }

    @Test("窗口不足一年时柱子更少：刚开始用的头几个月")
    func shortWindow() {
        let usage = makeUsage(by: "month", month: "", from: "2026-09", to: "2026-11", rows: [])
        #expect(Electricity.monthBars(usage).labels == ["9月", "10月", "11月"])
    }

    @Test("窗口的两头颠倒了就什么也不画")
    func reversedWindow() {
        let usage = makeUsage(by: "month", month: "", from: "2026-11", to: "2025-12", rows: [])
        #expect(Electricity.monthBars(usage).labels.isEmpty)
    }

    @Test("读不懂的窗口什么也不画")
    func unreadableWindow() {
        #expect(Electricity.monthBars(makeUsage(by: "month", month: "", from: "", to: "", rows: [])).labels.isEmpty)
        #expect(
            Electricity.monthBars(makeUsage(by: "month", month: "", from: "2026-01", to: "x", rows: [])).labels.isEmpty)
    }

    @Test("离谱的窗口最多画一百二十根，不会算个没完")
    func windowIsCapped() {
        let usage = makeUsage(by: "month", month: "", from: "1000-01", to: "9999-12", rows: [])
        #expect(Electricity.monthBars(usage).labels.count == 120)
    }
}

struct MeterNoteTests {
    @Test("没开接收时说怎么打开，并且不当成故障")
    func off() {
        let note = Electricity.describeMeter(makeMeterStatus(listening: false, address: "", clients: 0, reading: nil))
        #expect(note.tone == .idle)
        #expect(note.text.contains("还没有开启接收"))
        #expect(note.text.contains("系统管理"))
        #expect(note.text.contains("智能插座"))
    }

    @Test("让它监听却开不起来时，用服务器自己给的原因")
    func listenError() {
        let note = Electricity.describeMeter(
            makeMeterStatus(
                listening: false, address: "", listenError: "无法监听 0.0.0.0:1883：端口被占用", clients: 0, reading: nil))
        #expect(note == StatusNote(tone: .error, text: "无法监听 0.0.0.0:1883：端口被占用"))
    }

    @Test("还没有插座连上来时说在等，并说在哪监听")
    func waiting() {
        let note = Electricity.describeMeter(makeMeterStatus(address: "0.0.0.0:1883", clients: 0, reading: nil))
        #expect(note.tone == .idle)
        #expect(note.text.contains("0.0.0.0:1883"))
        #expect(note.text.contains("等插座连上来"))
    }

    @Test("已连上、等第一次上报")
    func connectedWaitingForFirstReport() {
        let note = Electricity.describeMeter(makeMeterStatus(clients: 1, reading: nil))
        #expect(note == StatusNote(tone: .ok, text: "插座已连接，等第一次上报…"))
    }

    @Test("连着的时候说最近一次上报是多久以前")
    func connectedWithAge() {
        #expect(Electricity.describeMeter(makeMeterStatus(clients: 1)).text == "插座已连接 · 刚刚上报")
        let twelve = MeterReading(power: 40, voltage: nil, current: nil, energy: nil, age: 12)
        #expect(
            Electricity.describeMeter(makeMeterStatus(clients: 1, reading: twelve))
                == StatusNote(tone: .ok, text: "插座已连接 · 12 秒前上报"))
    }

    @Test("刚刚上报的不写「0 秒前」，那读起来像出了故障")
    func justNow() {
        let four = MeterReading(power: 40, voltage: nil, current: nil, energy: nil, age: 4)
        #expect(Electricity.describeMeter(makeMeterStatus(clients: 1, reading: four)).text == "插座已连接 · 刚刚上报")
    }

    @Test("插座断了：警告，并说它最后一次说话是什么时候")
    func disconnected() {
        let old = MeterReading(power: 40, voltage: nil, current: nil, energy: nil, age: 185)
        let note = Electricity.describeMeter(makeMeterStatus(clients: 0, reading: old))
        #expect(note == StatusNote(tone: .warn, text: "插座已断开 · 最后一次上报：3 分钟 5 秒前"))
    }

    @Test("电压写一位小数、电流写到毫安，与状态栏悬停的写法一致")
    func electrical() {
        let reading = MeterReading(power: 48.2, voltage: 226.14, current: 0.2149, energy: nil, age: 0)
        #expect(Electricity.describeElectrical(reading) == "电压 226.1 V · 电流 0.215 A")
    }

    @Test("只写插座报了的")
    func electricalOnlyWhatWasReported() {
        #expect(
            Electricity.describeElectrical(MeterReading(power: 1, voltage: 230, current: nil, energy: nil, age: 0))
                == "电压 230.0 V")
        #expect(
            Electricity.describeElectrical(MeterReading(power: 1, voltage: nil, current: 0.5, energy: nil, age: 0))
                == "电流 0.500 A")
    }

    @Test("插座只报了功率时什么也不说")
    func electricalNothing() {
        #expect(
            Electricity.describeElectrical(MeterReading(power: 1, voltage: nil, current: nil, energy: nil, age: 0))
                .isEmpty)
    }

    @Test("刷新间隔与功率曲线的口径是 Web 的 5 秒、30 秒、12 小时、每分钟一点")
    func constants() {
        #expect(Electricity.statusInterval == .seconds(5))
        #expect(Electricity.usageInterval == .seconds(30))
        #expect(Electricity.powerSeconds == 43_200)
        #expect(Electricity.powerStep == 60)
    }
}
