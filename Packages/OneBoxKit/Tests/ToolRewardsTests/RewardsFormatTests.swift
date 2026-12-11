import Foundation
import Testing

@testable import ToolRewards

/// 积分、时长、日期与代理地址的写法，逐条对应 Web 的 `format.test.ts`。
struct RewardsFormatTests {
    @Test("积分按英文的千分位写，与设备的语言设置无关")
    func groupsThousands() {
        #expect(RewardsFormat.points(1_234_567) == "1,234,567")
        #expect(RewardsFormat.points(999) == "999")
        #expect(RewardsFormat.points(1000) == "1,000")
    }

    @Test("不知道的积分是破折号，不是 0；真的 0 就写 0")
    func unknownPointsAreNotZero() {
        #expect(RewardsFormat.points(nil) == "—")
        #expect(RewardsFormat.points(0) == "0")
    }

    @Test("只有获得的积分才加加号")
    func plusSignOnlyOnGains() {
        #expect(RewardsFormat.gain(35) == "+35")
        #expect(RewardsFormat.gain(1234) == "+1,234")
        #expect(RewardsFormat.gain(0) == "0")
        #expect(RewardsFormat.gain(-5) == "-5")
        #expect(RewardsFormat.gain(nil) == "—")
    }

    @Test("一轮运行用了多久")
    func elapsed() {
        #expect(RewardsFormat.elapsed(from: "2026-11-21T07:00:00Z", to: "2026-11-21T07:12:30Z") == "12 分钟 30 秒")
    }

    @Test(
        "缺一个时刻、读不懂或顺序不对时不写用时",
        arguments: [
            ("", "2026-11-21T07:12:30Z"),
            ("2026-11-21T07:00:00Z", ""),
            ("2026-11-21T07:12:30Z", "2026-11-21T07:00:00Z"),
            ("not a time", "also not"),
        ])
    func elapsedIsEmptyWhenItIsNotADuration(start: String, end: String) {
        #expect(RewardsFormat.elapsed(from: start, to: end).isEmpty)
    }

    // 用固定的时区构造，测试不依赖运行它的机器在哪个时区。
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func moment(day: Int, hour: Int, minute: Int = 0) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
        return ISO8601DateFormatter().string(from: date)
    }

    private var now: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 10, minute: 30))!
    }

    @Test("同一天里的任何时刻都是今天")
    func anyMomentOnTheSameDayIsToday() {
        #expect(RewardsFormat.isToday(moment(day: 23, hour: 0, minute: 5), now: now, timeZone: zone))
        #expect(RewardsFormat.isToday(moment(day: 23, hour: 23, minute: 59), now: now, timeZone: zone))
    }

    @Test("前一天的深夜与后一天的零点都不是今天")
    func theNeighbouringDaysAreNotToday() {
        #expect(!RewardsFormat.isToday(moment(day: 22, hour: 23, minute: 59), now: now, timeZone: zone))
        #expect(!RewardsFormat.isToday(moment(day: 24, hour: 0, minute: 0), now: now, timeZone: zone))
    }

    @Test("读不出时间就当不是今天", arguments: ["", "not a time"])
    func anUnreadableTimeIsNotToday(value: String) {
        #expect(!RewardsFormat.isToday(value, now: now, timeZone: zone))
    }

    @Test("代理地址去掉协议，留下主机与端口")
    func proxyLabelDropsTheScheme() {
        #expect(RewardsFormat.proxyLabel(url: "http://10.0.0.2", port: 8080) == "10.0.0.2:8080")
        #expect(RewardsFormat.proxyLabel(url: "socks5://proxy.example.com", port: 1080) == "proxy.example.com:1080")
        #expect(RewardsFormat.proxyLabel(url: "10.0.0.2", port: 3128) == "10.0.0.2:3128")
    }
}
