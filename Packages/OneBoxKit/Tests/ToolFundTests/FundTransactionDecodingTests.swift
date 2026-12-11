import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 流水与记交易回答的夹具 JSON，形状抄自后端的 `api_types.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct FundTransactionDecodingTests {
    private struct List: Decodable { let data: [FundTransaction] }
    private struct Trade: Decodable { let data: RecordTradeResult }
    private struct Funds: Decodable { let data: FundsPayload }

    @Test("流水：四种种类、两种状态，待确认的没有份额与净值")
    func decodesTheList() throws {
        let list = try Fixture.decode(List.self, from: "fund/transactions.json").data
        #expect(list.map(\.id) == [21, 18, 12, 1])
        #expect(
            list[0]
                == FundTransaction(
                    id: 21, kind: "dca", status: "pending", tradeDate: "2026-12-08", amount: 100, shares: nil,
                    nav: nil, createdAt: "2026-12-08T01:00:00Z"))
        #expect(
            list[1]
                == FundTransaction(
                    id: 18, kind: "dca", status: "confirmed", tradeDate: "2026-12-07", amount: 100, shares: 31.9959,
                    nav: 3.1256, createdAt: "2026-12-07T06:45:00Z"))
        #expect(list[2].kind == "sell" && list[2].shares == 200 && list[2].amount == 600)
        #expect(list[3].kind == "calibrate" && list[3].shares == 6400.1234 && list[3].nav == 3)
    }

    @Test("没有流水：空数组")
    func decodesAnEmptyList() throws {
        #expect(try Fixture.decode(List.self, from: "fund/transactions-empty.json").data.isEmpty)
    }

    @Test("记一笔待确认的买入：这笔流水与记完之后的基金")
    func decodesAPendingTrade() throws {
        let result = try Fixture.decode(Trade.self, from: "fund/trade-pending.json").data
        #expect(result.transaction.id == 23)
        #expect(result.transaction.kind == "buy")
        #expect(result.transaction.status == "pending")
        #expect(result.transaction.tradeDate == "2026-12-08")
        #expect(result.transaction.shares == nil)
        #expect(result.fund.id == 1)
        #expect(result.fund.pending.map(\.id) == [21])
    }

    @Test("记一笔已确认的卖出：份额与净值都有")
    func decodesAConfirmedTrade() throws {
        let result = try Fixture.decode(Trade.self, from: "fund/trade-confirmed.json").data
        #expect(result.transaction.kind == "sell")
        #expect(result.transaction.status == "confirmed")
        #expect(result.transaction.shares == 200)
        #expect(result.transaction.nav == 3)
    }

    @Test("不认识的新种类与状态也读得出来，展示时原样写")
    func tolerantOfNewKinds() throws {
        let json = """
            {"id":5,"kind":"split","status":"adjusted","trade_date":"2026-12-08","amount":null,"shares":12.5,\
            "nav":null,"created_at":"2026-12-08T01:00:00Z"}
            """
        let tx = try JSONDecoder().decode(FundTransaction.self, from: Data(json.utf8))
        #expect(tx.kind == "split" && tx.status == "adjusted" && tx.amount == nil && tx.shares == 12.5)
    }

    @Test("有归档的持仓：两只已归档，名字为空的那只也读得出来")
    func decodesArchivedFunds() throws {
        let payload = try Fixture.decode(Funds.self, from: "fund/funds-with-archived.json").data
        #expect(payload.archived.map(\.id) == [9, 10])
        #expect(
            payload.archived[0]
                == ArchivedFund(
                    id: 9, code: "000009", name: "示例旧基金", archivedAt: "2026-06-01", realized: 50, totalReturn: 50))
        #expect(payload.archived[1].name == "")
        #expect(payload.archived[1].realized == -12.5)
        #expect(!payload.isEmpty)
    }
}
