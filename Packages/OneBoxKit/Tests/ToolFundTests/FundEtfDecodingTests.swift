import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 夹具 JSON 的形状抄自后端的 `api_types.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct FundEtfDecodingTests {
    private struct Envelope: Decodable { let data: EtfSnapshot }

    private func snapshot(_ file: String) throws -> EtfSnapshot {
        try Fixture.decode(Envelope.self, from: "fund/\(file)").data
    }

    private func item(_ code: String, in snapshot: EtfSnapshot) throws -> EtfItem {
        try #require(snapshot.items.first { $0.code == code }, "夹具里没有 \(code)")
    }

    // MARK: 默认夹具

    @Test("默认夹具：整体的日期与十二只基金，顺序与后端名单一致")
    func decodeDefault() throws {
        let data = try snapshot("etf.json")
        #expect(data.generatedAt == "2026-12-08 15:00:08")
        #expect(data.baseDate == "2025-12-31")
        #expect(data.navDate == "2026-12-07")
        #expect(data.quoteTime == "2026-12-08 15:00:00")
        #expect(data.warnings.isEmpty)
        #expect(
            data.items.map(\.code) == [
                "159501", "513100", "513300", "159659", "159941", "159696", "513110", "159632", "513390", "159660",
                "159513", "513870",
            ])
    }

    @Test("一只基金：每个字段都读到")
    func decodeOneFund() throws {
        let fund = try item("159501", in: try snapshot("etf.json"))
        #expect(fund.symbol == "159501.SZ")
        #expect(fund.name == "嘉实纳斯达克100ETF")
        #expect(fund.baseNav == 1.6636)
        #expect(fund.baseNavDate == "2025-12-31")
        #expect(fund.nav == 1.8208)
        #expect(fund.navDate == "2026-12-07")
        #expect(fund.price == 2.1444)
        #expect(fund.iopv == 1.823)
        #expect(fund.quoteTime == "2026-12-08 15:00:00")
        #expect(abs(try #require(fund.growthPct) - 9.449386871844201) < 1e-9)
        #expect(abs(try #require(fund.premiumPct) - 17.630279758639624) < 1e-9)
        #expect(abs(try #require(fund.realPct) - -8.180892886795423) < 1e-9)
        #expect(fund.mgmtFeePct == 0.5)
        #expect(fund.custodyFeePct == 0.1)
        #expect(fund.totalFeePct == 0.6)
        #expect(fund.rank == 12)
        #expect(fund.awards == [.lowestFee])
    }

    @Test("名次是 1 到 12 各一个，按含金量从高到低；含金量等于增长减溢价")
    func ranksFollowTheRealFigure() throws {
        let data = try snapshot("etf.json")
        let ranked = data.items.sorted { ($0.rank ?? 0) < ($1.rank ?? 0) }
        #expect(ranked.map(\.rank) == (1...12).map { Optional($0) })
        let reals = try ranked.map { try #require($0.realPct) }
        #expect(reals == reals.sorted(by: >))
        for fund in data.items {
            let growth = try #require(fund.growthPct)
            let premium = try #require(fund.premiumPct)
            #expect(abs(try #require(fund.realPct) - (growth - premium)) < 1e-9, "\(fund.code)")
        }
    }

    @Test("三个奖项都有得主：含金量最高与溢价最低各一只，费率最低并列两只")
    func awardsInTheDefaultFixture() throws {
        let data = try snapshot("etf.json")
        #expect(FundEtfFormat.winners(data.items, award: .bestReal).map(\.code) == ["513390"])
        #expect(FundEtfFormat.winners(data.items, award: .lowestPremium).map(\.code) == ["513110"])
        #expect(FundEtfFormat.winners(data.items, award: .lowestFee).map(\.code) == ["159501", "513100"])
    }

    @Test("有两只基金的净值日与整体不一致：一只是年末净值日，一只是最新净值日")
    func oddDatesInTheDefaultFixture() throws {
        let data = try snapshot("etf.json")
        #expect(try item("159660", in: data).baseNavDate == "2025-12-30")
        #expect(try item("159513", in: data).navDate == "2026-12-04")
        let odd = data.items.filter { $0.baseNavDate != data.baseDate || $0.navDate != data.navDate }
        #expect(odd.map(\.code) == ["159660", "159513"])
    }

    @Test("默认夹具上卡片标题下的一行与顶部三块是预期的字")
    func presentationOfTheDefaultFixture() throws {
        let data = try snapshot("etf.json")
        #expect(FundEtfPresentation.meta(data) == "2025 年末起 · 净值 12-07 · 行情 12-08 15:00")
        let winners = FundEtfPresentation.winners(data)
        #expect(winners.map(\.names) == ["博时", "华泰柏瑞", "嘉实、国泰"])
        #expect(winners.map(\.value) == ["+7.98", "+0.62%", "0.60%"])
        #expect(winners.map(\.tone) == [.rise, .ink, .ink])
    }

    // MARK: 部分缺项

    @Test("部分缺项：没有行情的、什么都没有的、没有费率的、没有最新净值的，缺的都是 nil；告警有两条")
    func decodePartial() throws {
        let data = try snapshot("etf-partial.json")
        #expect(data.items.count == 12)
        #expect(data.warnings.count == 2)
        #expect(data.navDate == "2026-12-07", "整体的日期取各基金里最晚的")

        let noQuote = try item("159501", in: data)
        #expect(noQuote.price == nil && noQuote.iopv == nil && noQuote.premiumPct == nil && noQuote.realPct == nil)
        #expect(noQuote.quoteTime == "")
        #expect(noQuote.growthPct != nil && noQuote.totalFeePct == 0.6)
        #expect(noQuote.rank == nil, "缺含金量不参与排名")
        #expect(noQuote.awards == [.lowestFee], "费率还在，照样可以得奖")

        let blank = try item("513100", in: data)
        #expect(blank.baseNav == nil && blank.nav == nil && blank.price == nil && blank.iopv == nil)
        #expect(blank.growthPct == nil && blank.premiumPct == nil && blank.realPct == nil)
        #expect(blank.mgmtFeePct == nil && blank.custodyFeePct == nil && blank.totalFeePct == nil)
        #expect(blank.baseNavDate == "" && blank.navDate == "" && blank.quoteTime == "")
        #expect(blank.rank == nil && blank.awards.isEmpty)

        let noFee = try item("513300", in: data)
        #expect(noFee.mgmtFeePct == nil && noFee.custodyFeePct == nil && noFee.totalFeePct == nil)
        #expect(noFee.realPct != nil && noFee.rank == 4)

        let noNav = try item("159659", in: data)
        #expect(noNav.nav == nil && noNav.growthPct == nil && noNav.realPct == nil)
        #expect(noNav.premiumPct != nil && noNav.rank == nil)
    }

    @Test("部分缺项的夹具上，缺的格子写破折号，并给出「部分数据暂未更新」；整块并没有失败")
    func presentationOfThePartialFixture() throws {
        let data = try snapshot("etf-partial.json")
        #expect(FundEtfPresentation.hasWarnings(data))
        let rows = FundEtfPresentation.rows(data, sort: .real)
        #expect(rows.prefix(9).allSatisfy { $0.rankText != "—" })
        #expect(rows.suffix(3).allSatisfy { $0.rankText == "—" && $0.real == "—" }, "没有含金量的三只排在最后")
        let blank = try #require(rows.first { $0.item.code == "513100" })
        #expect(blank.growth == "—" && blank.premium == "—" && blank.fee == "—" && blank.navLine == "— → —")
        #expect(FundEtfPresentation.winners(data).map(\.names) == ["博时", "华泰柏瑞", "嘉实"], "国泰没有费率，费率最低只剩嘉实")
    }

    // MARK: 空与前向兼容

    @Test("名单是空的：基金列表是空数组而不是 null，页面据此写「暂无数据」")
    func decodeEmpty() throws {
        let data = try snapshot("etf-empty.json")
        #expect(data.items.isEmpty)
        #expect(data.warnings.isEmpty)
        #expect(data.navDate == "")
    }

    @Test("服务器将来加了新的奖项：旧版本不认识的略过，认识的照读，整块不会读不出来")
    func unknownAwardsAreIgnored() throws {
        let json = """
            {"code":"A","symbol":"A.SZ","name":"甲","base_nav":null,"base_nav_date":"","nav":null,"nav_date":"",\
            "price":null,"iopv":null,"quote_time":"","growth_pct":null,"premium_pct":null,"real_pct":null,\
            "mgmt_fee_pct":null,"custody_fee_pct":null,"total_fee_pct":null,"rank":null,\
            "awards":["best_real","some_future_award","lowest_fee"]}
            """
        let fund = try JSONDecoder().decode(EtfItem.self, from: Data(json.utf8))
        #expect(fund.awards == [.bestReal, .lowestFee])
    }

    @Test("数值字段写成整数也读得进来：后端的 0.5 可能写成 0、1")
    func integerLiteralsDecodeAsDoubles() throws {
        let json = """
            {"code":"A","symbol":"A.SZ","name":"甲","base_nav":1,"base_nav_date":"2025-12-31","nav":2,\
            "nav_date":"2026-12-07","price":3,"iopv":3,"quote_time":"","growth_pct":100,"premium_pct":0,\
            "real_pct":100,"mgmt_fee_pct":0,"custody_fee_pct":0,"total_fee_pct":0,"rank":1,"awards":[]}
            """
        let fund = try JSONDecoder().decode(EtfItem.self, from: Data(json.utf8))
        #expect(fund.baseNav == 1 && fund.nav == 2 && fund.growthPct == 100)
        #expect(fund.totalFeePct == 0, "费率 0 是合法值，不是缺失")
        #expect(FundEtfFormat.fee(fund.totalFeePct) == "0.00%")
    }
}
