import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 夹具 JSON 的形状抄自后端的 `ledger.go`（`history`、`calendarDay`）与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct BinanceHistoryDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func reply(_ file: String) throws -> BinanceHistoryReply {
        try Fixture.decode(Envelope<BinanceHistoryReply>.self, from: "binance/\(file)").data
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test("默认夹具：记账起点、今天、21 天的流水、三个月与一年的合计，每个字段都读到了")
    func decodesTheDefaultFixture() throws {
        let history = try #require(try reply("history.json").history)
        #expect(history.first == "2026-10-12")
        #expect(history.today == "2026-12-08")
        #expect(history.days.count == 21)
        #expect(history.days.first == BinanceCalendarDay(date: "2026-10-12", pnl: 5.2, ratio: 0.0052))
        #expect(history.days.last == BinanceCalendarDay(date: "2026-12-08", pnl: 12.34, ratio: 0.009966))
        #expect(history.months.map(\.label) == ["2026-10", "2026-11", "2026-12"])
        #expect(history.months.last == BinancePeriod(label: "2026-12", pnl: -30.2, opening: 1280.7, ratio: -0.023581))
        #expect(history.years == [BinancePeriod(label: "2026", pnl: 250.5, opening: 1000, ratio: 0.2505)])
    }

    @Test("账本还没开始记账时 history 是 null：读成 nil，不是解码失败")
    func decodesANullHistory() throws {
        #expect(try reply("history-empty.json").history == nil)
        #expect(try decode(BinanceHistoryReply.self, "{}").history == nil)
    }

    @Test("夹具的日期按旧到新排好，都落在记账起点与今天之间，一天只出现一次")
    func daysAreOrderedAndWithinTheBooks() throws {
        let history = try #require(try reply("history.json").history)
        let dates = history.days.map(\.date)
        #expect(dates == dates.sorted())
        #expect(Set(dates).count == dates.count)
        #expect(dates.allSatisfy { $0 >= history.first && $0 <= history.today })
    }

    @Test("夹具里逐日、按月、按年的数字相互对得上，也与默认状态夹具里的统计对得上")
    func fixturesAgreeWithEachOtherAndWithTheStats() throws {
        let history = try #require(try reply("history.json").history)
        let stats = try #require(
            try Fixture.decode(Envelope<BinanceReply>.self, from: "binance/state.json").data.stats)

        func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
        for month in history.months {
            let sum = history.days.filter { $0.date.hasPrefix(month.label) }.map(\.pnl).reduce(0, +)
            #expect(rounded(sum) == month.pnl, "\(month.label) 的逐日合计应当等于月合计")
        }
        #expect(rounded(history.months.map(\.pnl).reduce(0, +)) == history.years[0].pnl)
        #expect(history.days.last?.pnl == stats.today.pnl)
        #expect(history.today == stats.today.label)
        #expect(history.months.last?.pnl == stats.month.pnl)
        #expect(history.months.last?.label == stats.month.label)
        #expect(history.years[0].pnl == stats.year.pnl)
        #expect(history.years[0].pnl == stats.total.pnl)
        #expect(rounded(stats.startCapital + history.years[0].pnl) == stats.capital)
    }

    @Test("三个列表后端可能回 null（Go 的空切片）：读成空列表；first 与 today 缺了才是解码失败")
    func nullListsAreEmpty() throws {
        let history = try decode(
            BinanceHistory.self, #"{"first":"2026-11-01","today":"2026-11-24","days":null,"months":null,"years":null}"#)
        #expect(history == makeHistory())
        let missing = try decode(BinanceHistory.self, #"{"first":"2026-11-01","today":"2026-11-24"}"#)
        #expect(missing == makeHistory())

        #expect(throws: DecodingError.self) { try decode(BinanceHistory.self, #"{"today":"2026-11-24"}"#) }
        #expect(throws: DecodingError.self) { try decode(BinanceHistory.self, #"{"first":"2026-11-01"}"#) }
    }

    @Test("一天的收益率在线上叫 return；写成别的名字就是缺字段，不是 0")
    func theReturnKeyIsMappedToRatio() throws {
        let day = try decode(BinanceCalendarDay.self, #"{"date":"2026-11-02","pnl":3.5,"return":0.0035}"#)
        #expect(day == BinanceCalendarDay(date: "2026-11-02", pnl: 3.5, ratio: 0.0035))
        #expect(throws: DecodingError.self) {
            try decode(BinanceCalendarDay.self, #"{"date":"2026-11-02","pnl":3.5,"ratio":0.0035}"#)
        }
    }

    @Test("多出来的字段不碍事；一天缺了日期或净盈亏是解码失败")
    func extraKeysAreIgnoredAndMissingOnesFail() throws {
        let extra = #"{"date":"2026-11-02","pnl":3.5,"return":0.0035,"fee":0.1}"#
        #expect(try decode(BinanceCalendarDay.self, extra).pnl == 3.5)
        #expect(throws: DecodingError.self) { try decode(BinanceCalendarDay.self, #"{"pnl":3.5,"return":0}"#) }
        #expect(throws: DecodingError.self) {
            try decode(BinanceCalendarDay.self, #"{"date":"2026-11-02","return":0}"#)
        }
    }
}
