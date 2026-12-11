import Foundation
import Testing

@testable import ToolRewards

/// 定时运行的文字写法，逐条对应 Web 的 `schedule.test.ts`。
struct RewardsScheduleTests {
    @Test("每天一次的 cron 写成钟点")
    func readsAOnceADayExpressionAsAClockTime() {
        #expect(RewardsSchedule.describeCron("0 7 * * *") == "每天 07:00")
        #expect(RewardsSchedule.describeCron("30 23 * * *") == "每天 23:30")
    }

    @Test("超出范围的不当成钟点")
    func doesNotCallAnOutOfRangeTimeAClockTime() {
        #expect(RewardsSchedule.describeCron("61 7 * * *") == "cron 61 7 * * *")
        #expect(RewardsSchedule.describeCron("0 24 * * *") == "cron 0 24 * * *")
    }

    @Test("再复杂一点的写法原样显示，不猜")
    func showsAnythingMoreElaborateAsItWasWritten() {
        #expect(RewardsSchedule.describeCron("0 7,19 * * *") == "cron 0 7,19 * * *")
        #expect(RewardsSchedule.describeCron(" */30 * * * * ") == "cron */30 * * * *")
    }

    @Test("时间段写出起止两个整点")
    func namesTheTwoHours() {
        #expect(RewardsSchedule.describeWindow(start: 7, end: 9) == "每天 7–9 点之间随机")
        #expect(RewardsSchedule.describeWindow(start: 0, end: 24) == "每天 0–24 点之间随机")
    }

    @Test("下一次开跑的钟点按北京时间读，不随设备的时区变")
    func readsTheClockTimeAsBeijingWroteIt() {
        #expect(RewardsSchedule.nextClock("2026-11-25T08:23:41+08:00") == "08:23")
        #expect(RewardsSchedule.nextClock("2026-11-25T23:59:59+08:00") == "23:59")
    }

    @Test("没有计划或读不出来就是空串")
    func isEmptyWhenNothingIsPlannedOrItCannotBeRead() {
        #expect(RewardsSchedule.nextClock("").isEmpty)
        #expect(RewardsSchedule.nextClock("soon").isEmpty)
    }

    @Test("下拉里的整点：值加上「N 点」的标签")
    func listsWholeHours() {
        let options = RewardsSchedule.hourOptions(from: 0, to: 3)
        #expect(options.map(\.value) == [0, 1, 2, 3])
        #expect(options.map(\.label) == ["0 点", "1 点", "2 点", "3 点"])
        #expect(RewardsSchedule.hourOptions(from: 3, to: 0).isEmpty, "起点晚于终点就没有选项，不崩")
    }
}
