import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 夹具 JSON 的形状抄自后端的 `api_types.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct FundDecodingTests {
    private struct Envelope: Decodable { let data: FundsPayload }

    private func payload(_ file: String) throws -> FundsPayload {
        try Fixture.decode(Envelope.self, from: "fund/\(file)").data
    }

    @Test("默认夹具：今天、汇总、四只基金与净值状态")
    func decodeDefault() throws {
        let payload = try payload("funds.json")
        #expect(payload.today == "2026-12-08")
        #expect(payload.summary.value == 30042.23)
        #expect(payload.summary.cost == 28000)
        #expect(payload.summary.daily == 210.49)
        #expect(payload.summary.holdingReturn == 2042.23)
        #expect(payload.summary.realized == 120)
        #expect(payload.summary.totalReturn == 2162.23)
        #expect(payload.summary.navDate == "2026-12-07")
        #expect(payload.funds.map(\.id) == [1, 2, 3, 4])
        #expect(payload.archived.isEmpty)
        #expect(payload.nav == NavStatus(latestDate: "2026-12-07", expectedDate: "2026-12-07", behind: false))
        #expect(!payload.calendarDegraded)
        #expect(!payload.isEmpty)
    }

    @Test("一只有净值的基金：每个字段都读到")
    func decodeAFund() throws {
        let fund = try #require(payload("funds.json").funds.first)
        #expect(fund.id == 1)
        #expect(fund.code == "000001")
        #expect(fund.name == "示例纳斯达克100指数A")
        #expect(fund.nav == 3.1256)
        #expect(fund.navDate == "2026-12-07")
        #expect(fund.changePct == 1.23)
        #expect(fund.shares == 6400.1234)
        #expect(fund.cost == 18000)
        #expect(fund.value == 20004.23)
        #expect(fund.daily == 243.06)
        #expect(fund.holdingReturn == 2004.23)
        #expect(fund.realized == 0)
        #expect(fund.totalReturn == 2004.23)
        #expect(fund.dcaAmount == 100)
        #expect(fund.createdAt == "2026-01-05T09:30:00Z")
        #expect(fund.pending == [PendingItem(id: 21, kind: "dca", tradeDate: "2026-12-08", amount: 100, shares: nil)])
    }

    @Test("刚添加、还没有净值的基金：净值、净值日与涨跌幅都是 null，名字是空串")
    func decodeAFundWithoutNav() throws {
        let fund = try #require(payload("funds.json").funds.last)
        #expect(fund.name == "")
        #expect(fund.nav == nil)
        #expect(fund.navDate == nil)
        #expect(fund.changePct == nil)
        #expect(fund.shares == 0)
        #expect(fund.pending.map(\.kind) == ["buy"])
    }

    @Test("净值落后与节假日数据取不到：两个标志都读到")
    func decodeBehind() throws {
        let payload = try payload("funds-behind.json")
        #expect(payload.nav == NavStatus(latestDate: "2026-12-05", expectedDate: "2026-12-07", behind: true))
        #expect(payload.calendarDegraded)
        #expect(payload.summary.navDate == "2026-12-05")
    }

    @Test("什么都没有：一只基金也没有，净值日是 null")
    func decodeEmpty() throws {
        let payload = try payload("funds-empty.json")
        #expect(payload.isEmpty)
        #expect(payload.funds.isEmpty)
        #expect(payload.summary.navDate == nil)
        #expect(payload.nav.latestDate == nil)
    }

    @Test("只剩归档的基金：持仓是空的，但不算「什么都没有」")
    func decodeHistoryOnly() throws {
        let payload = try payload("funds-history-only.json")
        #expect(payload.funds.isEmpty)
        #expect(!payload.isEmpty)
        #expect(payload.archived == [sampleArchived()])
        #expect(payload.summary.realized == 50)
    }

    @Test("服务器日后加了新的流水种类：照样读得出来，原样留着")
    func anUnknownPendingKindStillDecodes() throws {
        let json = #"{"id":5,"kind":"split","trade_date":"2026-12-08","amount":null,"shares":12.5}"#
        let item = try JSONDecoder().decode(PendingItem.self, from: Data(json.utf8))
        #expect(item == PendingItem(id: 5, kind: "split", tradeDate: "2026-12-08", amount: nil, shares: 12.5))
    }

    @Test("缺了必有的字段（汇总）就读不出来，不替服务器编一份")
    func aMissingSummaryDoesNotDecode() {
        let json =
            #"{"today":"2026-12-08","funds":[],"archived":[],"nav":{"expected_date":"2026-12-08","behind":false},"calendar_degraded":false}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FundsPayload.self, from: Data(json.utf8))
        }
    }
}
