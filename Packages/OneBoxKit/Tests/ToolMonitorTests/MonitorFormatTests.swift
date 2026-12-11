import Foundation
import OneBoxCore
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `format.test.ts`：两个客户端对同一个读数要写出同一串字。
struct MonitorFormatTests {
    @Test("rate 是每秒多少：0 写成 0 B/s，读不到写破折号")
    func rate() {
        #expect(MonitorFormat.rate(0) == "0 B/s")
        #expect(MonitorFormat.rate(1536) == "1.5 KB/s")
        #expect(MonitorFormat.rate(125 * 1024 * 1024) == "125.0 MB/s")
        #expect(MonitorFormat.rate(.nan) == "—")
    }

    @Test("percent 保留一位小数，读不到写破折号")
    func percent() {
        #expect(MonitorFormat.percent(33.04) == "33.0%")
        #expect(MonitorFormat.percent(0) == "0.0%")
        #expect(MonitorFormat.percent(100) == "100.0%")
        #expect(MonitorFormat.percent(.nan) == "—")
        #expect(MonitorFormat.percent(.infinity) == "—")
    }

    @Test("load 保留两位小数，和 uptime 一样")
    func load() {
        #expect(MonitorFormat.load(2.294) == "2.29")
        #expect(MonitorFormat.load(0) == "0.00")
    }

    @Test("temperature 是摄氏度，一位小数")
    func temperature() {
        #expect(MonitorFormat.temperature(47.34) == "47.3 °C")
    }

    @Test("ago 五秒内写「刚刚」：「0 秒前」读起来像出了错")
    func agoJustNow() {
        #expect(MonitorFormat.ago(0) == "刚刚")
        #expect(MonitorFormat.ago(4) == "刚刚")
    }

    @Test("ago 之后写多久以前，写法与别处的时长一致")
    func agoDuration() {
        #expect(MonitorFormat.ago(5) == "5 秒前")
        #expect(MonitorFormat.ago(185) == "3 分钟 5 秒前")
    }

    // MARK: 时刻

    /// 2026-11-21 09:05:07，指定时区的墙上时间；测试里的时区写死，不依赖跑测试的机器在哪个时区。
    private func unix(in zone: TimeZone, _ month: Int = 11, _ day: Int = 21) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(year: 2026, month: month, day: day, hour: 9, minute: 5, second: 7)
        return Int(calendar.date(from: components)!.timeIntervalSince1970)
    }

    private let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    private let utc = TimeZone(identifier: "UTC")!

    @Test("实时与 1 小时的点间隔不到一分钟，时刻带秒")
    func momentShowsSecondsWhileStepsAreShort() {
        let moment = unix(in: shanghai)
        #expect(MonitorFormat.moment(moment, range: .live, timeZone: shanghai) == "09:05:07")
        #expect(MonitorFormat.moment(moment, range: .hour, timeZone: shanghai) == "09:05:07")
    }

    @Test("24 小时只到分钟")
    func momentShowsMinutesOverADay() {
        #expect(MonitorFormat.moment(unix(in: shanghai), range: .day, timeZone: shanghai) == "09:05")
    }

    @Test("7 天要带日期：同一个钟点会重复出现")
    func momentAddsTheDateOverAWeek() {
        #expect(MonitorFormat.moment(unix(in: shanghai), range: .week, timeZone: shanghai) == "11-21 09:05")
        #expect(MonitorFormat.moment(unix(in: shanghai, 1, 5), range: .week, timeZone: shanghai) == "01-05 09:05")
    }

    @Test("时刻按读者所在的时区取：同一个瞬间在两个时区写出不同的钟点")
    func momentFollowsTheReadersTimeZone() {
        let moment = unix(in: shanghai)
        #expect(MonitorFormat.moment(moment, range: .live, timeZone: shanghai) == "09:05:07")
        #expect(MonitorFormat.moment(moment, range: .live, timeZone: utc) == "01:05:07")
        // 跨了零点，日期也跟着变。
        #expect(MonitorFormat.moment(moment, range: .week, timeZone: utc) == "11-21 01:05")
        #expect(
            MonitorFormat.moment(unix(in: shanghai, 11, 21) - 9 * 3600, range: .week, timeZone: shanghai)
                == "11-21 00:05")
        #expect(
            MonitorFormat.moment(unix(in: shanghai, 11, 21) - 9 * 3600, range: .week, timeZone: utc) == "11-20 16:05")
    }

    // MARK: 进程状态与系统

    @Test(
        "进程状态翻成中文",
        arguments: [
            ("running", "运行"), ("sleep", "睡眠"), ("idle", "空闲"), ("blocked", "等待 I/O"), ("stop", "已停止"),
            ("zombie", "僵尸"), ("wait", "等待"), ("lock", "等锁"), ("system", "内核"),
        ])
    func processState(state: String, expected: String) {
        #expect(MonitorFormat.processState(state) == expected)
    }

    @Test("系统没告诉状态时是破折号，不认识的状态原样显示")
    func processStateFallbacks() {
        #expect(MonitorFormat.processState("") == "—")
        #expect(MonitorFormat.processState("daemon") == "daemon")
    }

    @Test("系统名写发行版与版本；没有版本时不留多余的空格；发行版也读不到时退回内核名")
    func system() throws {
        #expect(MonitorFormat.system(try makeSnapshot().host) == "debian 12.7")
        let noVersion = try makeSnapshot {
            $0.set("host.platform", "arch")
            $0.set("host.platform_version", "")
        }
        #expect(MonitorFormat.system(noVersion.host) == "arch")
        let unknown = try makeSnapshot {
            $0.set("host.platform", "")
            $0.set("host.platform_version", "")
        }
        #expect(MonitorFormat.system(unknown.host) == "linux")
    }

    // MARK: fixed 与 Format.toFixed 是同一个

    @Test("fixed 就是 Format.toFixed：监控页的读数与别的页写同一串")
    func fixedForwardsToTheSharedWriter() {
        #expect(MonitorFormat.fixed(0.125, 2) == Format.toFixed(0.125, 2))
        #expect(MonitorFormat.fixed(47.34, 1) == "47.3")
        #expect(MonitorFormat.temperature(47.34) == "47.3 °C")
    }
}
