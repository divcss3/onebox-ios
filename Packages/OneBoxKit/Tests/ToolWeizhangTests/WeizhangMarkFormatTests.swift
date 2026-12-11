import Testing

@testable import ToolWeizhang

/// 打点时刻永远写成北京时间，不随设备所在的时区变（与 Web 的 `formatMarkTime` 一致）。
struct WeizhangMarkFormatTests {
    @Test("UTC 毫秒写成北京时间的年月日时分秒")
    func formatsInBeijingTime() {
        // 2026-12-08 02:00:00 UTC。
        #expect(WeizhangFormat.markTime(epochMs: 1_796_695_200_000) == "2026-12-08 10:00:00")
    }

    @Test("毫秒舍去，不四舍五入")
    func dropsTheMilliseconds() {
        #expect(WeizhangFormat.markTime(epochMs: 1_796_695_200_999) == "2026-12-08 10:00:00")
        #expect(WeizhangFormat.markTime(epochMs: 1_796_695_199_999) == "2026-12-08 09:59:59")
    }

    @Test("跨过北京时间的零点：UTC 的前一天傍晚是北京时间的次日凌晨")
    func crossesMidnightInBeijing() {
        // 2026-12-07 16:30:05 UTC。
        #expect(WeizhangFormat.markTime(epochMs: 1_796_661_005_000) == "2026-12-08 00:30:05")
    }

    @Test("个位数的月、日、时、分、秒补零")
    func padsEveryField() {
        // 2026-01-02 03:04:05 UTC 即北京时间 11:04:05。
        #expect(WeizhangFormat.markTime(epochMs: 1_767_323_045_000) == "2026-01-02 11:04:05")
    }

    @Test("超出日期范围的数是空串，不崩")
    func outOfRangeIsEmpty() {
        #expect(WeizhangFormat.markTime(epochMs: Int.max).isEmpty)
        #expect(WeizhangFormat.markTime(epochMs: Int.min + 1).isEmpty)
    }
}
