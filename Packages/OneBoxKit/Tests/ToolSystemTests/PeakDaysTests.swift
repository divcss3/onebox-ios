import Testing

@testable import ToolSystem

struct PeakDaysTests {
    @Test("常见形状读写一致")
    func roundTrip() {
        for (input, want) in [
            ("1-5", "1-5"),
            ("1,3,5", "1,3,5"),
            ("1-3,5", "1-3,5"),
            ("6,7", "6-7"),
            ("1", "1"),
            ("", ""),
        ] {
            #expect(PeakDays.format(PeakDays.parse(input)) == want)
        }
    }

    @Test("七个胶囊标签")
    func labels() {
        #expect(PeakDays.labels == ["一", "二", "三", "四", "五", "六", "日"])
    }
}
