import Foundation
import Testing

@testable import OneBoxCore

@Suite("DateParsing")
struct DateParsingTests {
    // 2026-11-20 02:00:00 UTC，也就是北京时间 10:00:00。
    private let tenInBeijing = Date(timeIntervalSince1970: 1_795_140_000)

    @Test("ISO 8601 带 Z 的时间")
    func parsesZulu() {
        #expect(DateParsing.iso8601("2026-11-20T02:00:00Z") == tenInBeijing)
    }

    @Test("ISO 8601 带时区偏移的时间，折算成同一个时刻")
    func parsesOffsets() {
        #expect(DateParsing.iso8601("2026-11-20T10:00:00+08:00") == tenInBeijing)
        #expect(DateParsing.iso8601("2026-11-19T21:00:00-05:00") == tenInBeijing)
    }

    @Test("ISO 8601 带毫秒与不带毫秒都能读")
    func parsesWithAndWithoutFractionalSeconds() {
        let withFraction = DateParsing.iso8601("2026-11-20T02:00:00.250Z")

        #expect(withFraction == tenInBeijing.addingTimeInterval(0.25))
        #expect(DateParsing.iso8601("2026-11-20T02:00:00Z") == tenInBeijing)
    }

    @Test("只有日期时按 UTC 零点算（与浏览器的 Date 一致）")
    func parsesDateOnlyAsUTCMidnight() {
        #expect(DateParsing.iso8601("2026-11-20") == Date(timeIntervalSince1970: 1_795_132_800))
    }

    @Test("读不懂的是 nil：空串、自然语言、月份越界", arguments: ["", "last tuesday", "2026-13-01T00:00:00Z", "2026-11-20 10:00:00"])
    func rejectsGarbage(text: String) {
        #expect(DateParsing.iso8601(text) == nil)
    }

    @Test("北京时间的墙上时间按 Asia/Shanghai 折算，与设备所在的时区无关")
    func parsesBeijingWallClock() {
        #expect(DateParsing.beijing("2026-11-20 10:00:00") == tenInBeijing)
    }

    @Test("北京时间也接受 T 分隔、也可以不写秒")
    func beijingAcceptsTAndNoSeconds() {
        #expect(DateParsing.beijing("2026-11-20T10:00:00") == tenInBeijing)
        #expect(DateParsing.beijing("2026-11-20 10:00") == tenInBeijing)
    }

    @Test(
        "北京时间不存在的日期与格式不对的串是 nil，不会悄悄进位到下个月",
        arguments: ["2026-02-31 10:00:00", "2026-11-20 25:00:00", "2026-11-20", "10:00:00", "", "2026-11-20 10:00:00Z"])
    func beijingRejectsImpossibleDates(text: String) {
        #expect(DateParsing.beijing(text) == nil)
    }
}
