import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 夹具 JSON 的形状抄自后端的 `api_types.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct FundHistoryDecodingTests {
    private struct Envelope: Decodable { let data: FundHistory }

    private func history(_ file: String) throws -> FundHistory {
        try Fixture.decode(Envelope.self, from: "fund/\(file)").data
    }

    @Test("默认夹具：今天、首尾净值日、点与休息日")
    func decodeDefault() throws {
        let history = try history("history.json")
        #expect(history.today == "2026-12-08")
        #expect(history.firstDate == "2026-08-17")
        #expect(history.latestDate == "2026-12-07")
        #expect(history.points.count == 74)
        #expect(history.restDays.contains("2026-11-26"))
        #expect(history.restDays.contains("2026-12-25"), "将来的休息日也在名单里")
        #expect(history.restDays == history.restDays.sorted())
    }

    @Test("一个点：六个字段都读到；最后一个点与汇总卡上的数对得上")
    func decodeAPoint() throws {
        let history = try history("history.json")
        let first = try #require(history.points.first)
        #expect(first.date == "2026-08-17")
        #expect(first.cost == 20000)
        #expect(first.daily == 7.35)
        #expect(first.totalReturn == -302.65)
        #expect(first.value == 19697.35)
        #expect(first.realized == 0)
        let last = try #require(history.points.last)
        #expect(last.date == "2026-12-07")
        #expect(last.value == 30042.23)
        #expect(last.cost == 28000)
        #expect(last.daily == 210.49)
        #expect(last.totalReturn == 2162.23)
        #expect(last.realized == 120)
    }

    @Test("点按净值日升序；曲线先在零线以下、后来越过零线（夹具要让两种颜色都出现）")
    func shapeOfTheFixture() throws {
        let points = try history("history.json").points
        #expect(points.map(\.date) == points.map(\.date).sorted())
        #expect(Set(points.map(\.date)).count == points.count)
        #expect(points.contains { $0.totalReturn < 0 })
        #expect(points.last.map { $0.totalReturn > 0 } == true)
        #expect(FundChartMath.runs(of: points.map(\.totalReturn)).count == 2)
    }

    @Test("一个点也没有：首尾净值日是 null，列表是空数组而不是 null")
    func decodeEmpty() throws {
        let history = try history("history-empty.json")
        #expect(history.today == "2026-12-08")
        #expect(history.firstDate == nil)
        #expect(history.latestDate == nil)
        #expect(history.points.isEmpty)
        #expect(history.restDays.isEmpty)
    }

    @Test("夹具里的休息日都是工作日：服务器不把周末报成休息日")
    func restDaysAreWeekdays() throws {
        for day in try history("history.json").restDays {
            let weekday = try #require(FundDates.weekday(day))
            #expect((1...5).contains(weekday), "\(day)")
        }
    }
}
