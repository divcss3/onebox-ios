import Foundation
import Testing

@testable import ToolFund

/// 卡片上各处的文字怎么拼，逻辑逐条抄自 Web 的 `NasdaqEtf.vue` 与它的测试。
struct FundEtfPresentationTests {
    // MARK: 标题下一行

    @Test("标题下一行写起算年份、净值日与行情时间；放不下时一段一行，各段就是这三段")
    func metaLine() {
        let snapshot = sampleEtfSnapshot()
        #expect(FundEtfPresentation.meta(snapshot) == "2025 年末起 · 净值 10-22 · 行情 10-23 16:15")
        #expect(FundEtfPresentation.metaParts(snapshot) == ["2025 年末起", "净值 10-22", "行情 10-23 16:15"])
    }

    @Test("净值日或行情时间是空的，就不写那一段；起算年份总在")
    func metaSkipsMissingParts() {
        #expect(FundEtfPresentation.meta(sampleEtfSnapshot(navDate: "")) == "2025 年末起 · 行情 10-23 16:15")
        #expect(FundEtfPresentation.meta(sampleEtfSnapshot(quoteTime: "")) == "2025 年末起 · 净值 10-22")
        #expect(FundEtfPresentation.meta(sampleEtfSnapshot(navDate: "", quoteTime: "")) == "2025 年末起")
        #expect(FundEtfPresentation.metaParts(sampleEtfSnapshot(navDate: "", quoteTime: "")) == ["2025 年末起"])
    }

    @Test("起算年份取日期的前四位，换了一年就跟着换")
    func metaFollowsTheBaseYear() {
        let line = FundEtfPresentation.meta(sampleEtfSnapshot(baseDate: "2026-12-31"))
        #expect(line.hasPrefix("2026 年末起"))
    }

    @Test("行情时间不是标准格式也不崩：能截多少截多少，与 Web 的 slice 一致")
    func metaWithShortQuoteTime() {
        #expect(FundEtfPresentation.meta(sampleEtfSnapshot(navDate: "", quoteTime: "2026")) == "2025 年末起 · 行情 ")
        #expect(
            FundEtfPresentation.meta(sampleEtfSnapshot(navDate: "", quoteTime: "2026-10-23")) == "2025 年末起 · 行情 10-23")
    }

    // MARK: 提示

    @Test("后端说部分数据没更新时给一句提示，没有就不给；原因不写出来")
    func partialNotice() {
        #expect(!FundEtfPresentation.hasWarnings(sampleEtfSnapshot()))
        #expect(FundEtfPresentation.hasWarnings(sampleEtfSnapshot(warnings: ["天天基金费率 513390: HTTP 502"])))
    }

    // MARK: 得奖块

    @Test("顶部给出三个奖项的得主与指标，并列的都写上")
    func winnersWithTies() {
        let winners = FundEtfPresentation.winners(sampleEtfSnapshot())
        #expect(winners.map(\.label) == ["含金量最高", "溢价最低", "费率最低"])
        #expect(winners.map(\.names) == ["博时", "大成", "嘉实、大成"])
        #expect(winners.map(\.value) == ["-0.83", "+9.91%", "0.60%"])
    }

    @Test("得奖块的颜色：含金量带涨跌色（负的是跌），溢价与费率是正文色")
    func winnerTones() {
        #expect(FundEtfPresentation.winners(sampleEtfSnapshot()).map(\.tone) == [.fall, .ink, .ink])
        let positive = [etfItem(code: "A", real: 1.5, awards: [.bestReal])]
        #expect(FundEtfPresentation.winners(sampleEtfSnapshot(items: positive)).first?.tone == .rise)
    }

    @Test("没有人得奖的奖项不出块")
    func winnersSkipAwardsNobodyWon() {
        let items = sampleEtfItems().map { item in
            etfItem(
                code: item.code, exchange: "SZ", name: item.name, real: item.realPct,
                rank: item.rank, awards: item.awards.filter { $0 != .lowestFee })
        }
        let winners = FundEtfPresentation.winners(sampleEtfSnapshot(items: items))
        #expect(winners.map(\.award) == [.bestReal, .lowestPremium])
        #expect(FundEtfPresentation.winners(sampleEtfSnapshot(items: [])).isEmpty)
    }

    @Test("并列的得主取第一名的数写指标，名字按名单里的顺序")
    func tiedWinnersShowTheFirstFigure() {
        let items = [
            etfItem(code: "A", name: "甲纳斯达克100ETF", totalFee: 0.6, awards: [.lowestFee]),
            etfItem(code: "B", name: "乙纳斯达克100ETF", totalFee: 0.6, awards: [.lowestFee]),
            etfItem(code: "C", name: "丙纳斯达克100ETF", totalFee: 0.9),
        ]
        let winner = FundEtfPresentation.winners(sampleEtfSnapshot(items: items)).first
        #expect(winner?.names == "甲、乙")
        #expect(winner?.value == "0.60%")
    }

    // MARK: 基金卡片

    @Test("默认按含金量从高到低排，卡片写出含金量、增长、溢价、费率与净值")
    func rowsInTheDefaultOrder() throws {
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(), sort: .real)
        #expect(rows.map(\.shortName) == ["博时", "大成", "嘉实"])
        let first = try #require(rows.first)
        #expect(first.item.symbol == "513390.SH")
        #expect(first.rankText == "1")
        #expect(first.tags == ["含金量最高"])
        #expect(first.real == "-0.83")
        #expect(first.growth == "+9.38%")
        #expect(first.premium == "+10.21%")
        #expect(first.fee == "0.65%")
        #expect(first.navLine == "1.9887 → 2.1752")
    }

    @Test("一张卡片上的徽标按奖项的固定顺序写，与基金身上记的顺序无关")
    func tagsFollowTheAwardOrder() throws {
        let item = etfItem(code: "A", awards: [.lowestFee, .bestReal])
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(items: [item]), sort: .real)
        #expect(try #require(rows.first).tags == ["含金量最高", "费率最低"])
    }

    @Test("某只基金的净值日与整体不一致时在净值后标出")
    func oddNavDatesAreFlagged() {
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(), sort: .real)
        #expect(rows[1].navLine == "1.4863 → 1.6148（10-21）")
        #expect(!rows[2].navLine.contains("（"))
    }

    @Test("年末净值的日期与整体不一致时标在年末净值后面")
    func oddBaseDatesAreFlagged() {
        let item = etfItem(code: "A", baseNavDate: "2025-12-30")
        let line = FundEtfPresentation.rows(sampleEtfSnapshot(items: [item]), sort: .real).first?.navLine
        #expect(line == "1.5000（12-30） → 1.6000")
    }

    @Test("两头的净值日都不一致就两处都标")
    func bothDatesFlagged() {
        let item = etfItem(code: "A", baseNavDate: "2025-12-30", navDate: "2026-10-20")
        let line = FundEtfPresentation.rows(sampleEtfSnapshot(items: [item]), sort: .real).first?.navLine
        #expect(line == "1.5000（12-30） → 1.6000（10-20）")
    }

    @Test("没有净值日（整只基金缺数据）不标；净值写破折号")
    func missingNavDatesAreNotFlagged() {
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(items: [etfBlank(code: "X")]), sort: .real)
        #expect(rows.first?.navLine == "— → —")
    }

    @Test("缺的数用破折号，排序时缺数据的排在最后，名次也是破折号")
    func missingFiguresAreDashes() throws {
        let items = sampleEtfItems() + [etfBlank(code: "513100", name: "国泰纳斯达克100ETF")]
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(items: items), sort: .real)
        let last = try #require(rows.last)
        #expect(last.shortName == "国泰")
        #expect([last.real, last.growth, last.premium, last.fee, last.rankText] == Array(repeating: "—", count: 5))
        #expect(last.tags.isEmpty)
        #expect(last.realTone == .soft)
        #expect(last.growthTone == .soft)
    }

    @Test("涨红跌绿：增长为正用涨色，含金量为负用跌色")
    func tones() throws {
        let first = try #require(FundEtfPresentation.rows(sampleEtfSnapshot(), sort: .real).first)
        #expect(first.growthTone == .rise)
        #expect(first.realTone == .fall)
    }

    @Test("切换排序：溢价从低到高，增长从高到低")
    func switchingTheSort() {
        let snapshot = sampleEtfSnapshot()
        #expect(FundEtfPresentation.rows(snapshot, sort: .premium).map(\.shortName) == ["大成", "博时", "嘉实"])
        #expect(FundEtfPresentation.rows(snapshot, sort: .growth).map(\.shortName) == ["嘉实", "博时", "大成"])
    }

    // MARK: 读屏

    @Test("读屏：一张卡片读成一句话，名次放在名字后面，数字都带上自己的名字")
    func rowSummary() throws {
        let first = try #require(FundEtfPresentation.rows(sampleEtfSnapshot(), sort: .real).first)
        #expect(
            FundEtfPresentation.rowSummary(first)
                == "博时，513390.SH，第 1 名，含金量最高，含金量 -0.83，增长 +9.38%，溢价 +10.21%，费率 0.65%，1.9887 → 2.1752")
    }

    @Test("读屏：没有名次的基金说「暂无名次」，不念破折号")
    func unrankedSummary() throws {
        let rows = FundEtfPresentation.rows(sampleEtfSnapshot(items: [etfBlank(code: "513100")]), sort: .real)
        let summary = FundEtfPresentation.rowSummary(try #require(rows.first))
        #expect(summary.contains("，暂无名次，"))
        #expect(!summary.contains("第"))
    }

    @Test("读屏：一个得奖块读成「奖项，得主，指标」")
    func winnerSummary() throws {
        let winner = try #require(FundEtfPresentation.winners(sampleEtfSnapshot()).last)
        #expect(FundEtfPresentation.winnerSummary(winner) == "费率最低，嘉实、大成，0.60%")
    }
}
