import Foundation
import Testing

@testable import ToolFund

/// 逐条对应 Web 的 `sort.test.ts`、`fundType.test.ts`、`holdingsCollapse.test.ts`。
struct FundSortTests {
    private let funds = [
        sampleFund(id: 1, value: 20004.23, daily: 243.06, totalReturn: 2004.23),
        sampleFund(id: 2, value: 7204.8, daily: -32.57, totalReturn: 324.8),
        sampleFund(id: 3, value: 2833.2, daily: 0, totalReturn: -166.8),
        sampleFund(id: 4, value: 0, daily: 0, totalReturn: 0),
    ]

    @Test("默认按市值从大到小")
    func standardIsValueDescending() {
        #expect(FundSort.standard == FundSort(field: .value, desc: true))
        #expect(FundSort.standard.sorted(funds).map(\.id) == [1, 2, 3, 4])
    }

    @Test("按日收益从大到小；两只相等时按编号，免得刷新时顺序跳动")
    func dailyDescendingBreaksTiesById() {
        #expect(FundSort(field: .daily, desc: true).sorted(funds).map(\.id) == [1, 3, 4, 2])
    }

    @Test("升序时相等的仍是编号从小到大，不跟着方向反过来")
    func ascendingKeepsTheTieOrder() {
        #expect(FundSort(field: .daily, desc: false).sorted(funds).map(\.id) == [2, 3, 4, 1])
    }

    @Test("按总收益从大到小；亏损的排在最后")
    func totalReturn() {
        #expect(FundSort(field: .totalReturn, desc: true).sorted(funds).map(\.id) == [1, 2, 4, 3])
        #expect(FundSort(field: .totalReturn, desc: false).sorted(funds).map(\.id) == [3, 4, 2, 1])
    }

    @Test("打乱了顺序也排得一样，不改原来的数组")
    func orderDoesNotDependOnTheInputOrder() {
        let shuffled = [funds[2], funds[0], funds[3], funds[1]]
        #expect(FundSort.standard.sorted(shuffled).map(\.id) == [1, 2, 3, 4])
        #expect(shuffled.map(\.id) == [3, 1, 4, 2])
    }

    @Test("点正在用的那一项在升降序之间切换，点另一项默认降序")
    func pickingAField() {
        let value = FundSort(field: .value, desc: true)
        #expect(value.next(.value) == FundSort(field: .value, desc: false))
        #expect(value.next(.value).next(.value) == value)
        #expect(value.next(.daily) == FundSort(field: .daily, desc: true))
        #expect(FundSort(field: .daily, desc: false).next(.totalReturn) == FundSort(field: .totalReturn, desc: true))
    }

    @Test("字段的原始值就是 Web 存进 localStorage 的名字")
    func rawValuesMatchTheWeb() {
        #expect(FundSortField.allCases.map(\.rawValue) == ["value", "daily", "total_return"])
    }
}

struct FundTypeTests {
    @Test(
        "按名字里的关键字认类型：纳指、标普、罗素各一种色块，景顺用它家的 logo",
        arguments: [
            ("示例纳斯达克100指数A", FundType.index(text: "100", tone: .nasdaq)),
            ("示例纳指ETF联接", .index(text: "100", tone: .nasdaq)),
            ("示例标普500指数", .index(text: "500", tone: .sp500)),
            ("Example S&P 500 Fund", .index(text: "500", tone: .sp500)),
            ("示例美国成长精选", .index(text: "1000", tone: .russell)),
            ("示例罗素1000", .index(text: "1000", tone: .russell)),
            ("Example Russell 1000", .index(text: "1000", tone: .russell)),
            ("示例景顺长城成长混合", .logo),
        ])
    func recognizes(name: String, expected: FundType) {
        #expect(FundType.of(name) == expected)
    }

    @Test("景顺排在最前：它家的基金不管跟踪什么都用 logo；名字里同时有几个指数时纳指优先")
    func precedence() {
        #expect(FundType.of("景顺长城纳斯达克科技") == .logo)
        #expect(FundType.of("纳斯达克与标普组合") == .index(text: "100", tone: .nasdaq))
        #expect(FundType.of("标普与罗素组合") == .index(text: "500", tone: .sp500))
    }

    @Test("认不出的名字没有图标，空名字也一样")
    func unknown() {
        #expect(FundType.of("示例债券基金") == nil)
        #expect(FundType.of("") == nil)
    }

    @Test("英文关键字不分大小写")
    func caseInsensitive() {
        #expect(FundType.of("RUSSELL 1000 index") == .index(text: "1000", tone: .russell))
        #expect(FundType.of("s&p500") == .index(text: "500", tone: .sp500))
    }
}

struct FundPreferencesTests {
    @Test("没存过：按市值降序，持仓展开")
    func defaults() {
        let (preferences, cleanUp) = uniquePreferences()
        defer { cleanUp() }
        #expect(preferences.readSort() == .standard)
        #expect(preferences.readHoldingsOpen())
    }

    @Test("排序存了就读得回来，存的是 {field, desc} 的 JSON，字段名与 Web 一致")
    func sortRoundTrips() throws {
        let (preferences, cleanUp) = uniquePreferences()
        defer { cleanUp() }
        preferences.write(sort: FundSort(field: .totalReturn, desc: false))
        #expect(preferences.readSort() == FundSort(field: .totalReturn, desc: false))
        let suite = try #require(preferences.suiteName)
        let stored = try #require(UserDefaults(suiteName: suite)?.string(forKey: "fund.sort"))
        let object = try #require(JSONSerialization.jsonObject(with: Data(stored.utf8)) as? [String: Any])
        #expect(object["field"] as? String == "total_return")
        #expect(object["desc"] as? Bool == false)
    }

    @Test("存坏了的排序回到默认：不因为一个坏值让页面起不来")
    func corruptSortFallsBack() throws {
        let (preferences, cleanUp) = uniquePreferences()
        defer { cleanUp() }
        let suite = try #require(preferences.suiteName)
        let defaults = try #require(UserDefaults(suiteName: suite))
        for bad in ["", "not json", #"{"field":"nope","desc":true}"#, #"{"field":"daily"}"#, "42"] {
            defaults.set(bad, forKey: "fund.sort")
            #expect(preferences.readSort() == .standard, "存的是 \(bad)")
        }
    }

    @Test("持仓折叠状态：只有 v2 里明确存了 false 才收起，别的都展开")
    func holdingsOpen() throws {
        let (preferences, cleanUp) = uniquePreferences()
        defer { cleanUp() }
        preferences.write(holdingsOpen: false)
        #expect(!preferences.readHoldingsOpen())
        preferences.write(holdingsOpen: true)
        #expect(preferences.readHoldingsOpen())
        let suite = try #require(preferences.suiteName)
        let defaults = try #require(UserDefaults(suiteName: suite))
        for other in ["", "no", "0", "FALSE", "garbage"] {
            defaults.set(other, forKey: "fund.holdings.open.v2")
            #expect(preferences.readHoldingsOpen(), "存的是 \(other)")
        }
        defaults.set("false", forKey: "fund.holdings.open.v2")
        #expect(!preferences.readHoldingsOpen())
    }

    @Test("旧键里存了收起也先展开一次：迁移到 v2 后不再读旧键")
    func holdingsOpenMigratesFromLegacyKey() throws {
        let (preferences, cleanUp) = uniquePreferences()
        defer { cleanUp() }
        let suite = try #require(preferences.suiteName)
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set("false", forKey: "fund.holdings.open")
        #expect(preferences.readHoldingsOpen())
        #expect(defaults.string(forKey: "fund.holdings.open.v2") == "true")
    }

    @Test("两份偏好各管各的套件，互不串")
    func suitesAreIsolated() {
        let (first, cleanFirst) = uniquePreferences()
        let (second, cleanSecond) = uniquePreferences()
        defer {
            cleanFirst()
            cleanSecond()
        }
        first.write(sort: FundSort(field: .daily, desc: true))
        first.write(holdingsOpen: false)
        #expect(second.readSort() == .standard)
        #expect(second.readHoldingsOpen())
    }
}

struct FundPresentationTests {
    @Test("卡片上的名字是去掉首尾空白的名称；名称是空白就写代码")
    func displayName() {
        #expect(FundPresentation.displayName(sampleFund(name: "  示例基金 ")) == "示例基金")
        #expect(FundPresentation.displayName(sampleFund(code: "000004", name: "")) == "000004")
        #expect(FundPresentation.displayName(sampleFund(code: "000004", name: "  \n ")) == "000004")
    }

    @Test("代码行是「代码 · 净值日（月-日，不显示年份）」；还没有净值日写破折号")
    func codeLine() {
        #expect(FundPresentation.codeLine(sampleFund(code: "000001", navDate: "2026-12-07")) == "000001 · 12-07")
        #expect(FundPresentation.codeLine(sampleFund(code: "000004", navDate: nil)) == "000004 · —")
    }

    @Test("涨跌幅：正数带加号，两位小数；没有就没有这一段")
    func changeText() {
        #expect(FundPresentation.changeText(sampleFund(changePct: 1.23)) == "+1.23%")
        #expect(FundPresentation.changeText(sampleFund(changePct: -0.45)) == "-0.45%")
        #expect(FundPresentation.changeText(sampleFund(changePct: 0)) == "0.00%")
        #expect(FundPresentation.changeText(sampleFund(changePct: nil)) == nil)
    }

    @Test("定投徽标写金额，整数不带小数点；没开定投没有徽标")
    func dcaBadge() {
        #expect(FundPresentation.dcaBadge(sampleFund(dcaAmount: 100)) == "定 100")
        #expect(FundPresentation.dcaBadge(sampleFund(dcaAmount: 12.5)) == "定 12.5")
        #expect(FundPresentation.dcaBadge(sampleFund(dcaAmount: 0)) == nil)
    }

    @Test("待确认徽标写笔数；没有待确认的流水没有徽标")
    func pendingBadge() {
        let item = PendingItem(id: 1, kind: "dca", tradeDate: "2026-12-08", amount: 100, shares: nil)
        #expect(FundPresentation.pendingBadge(sampleFund(pending: [item])) == "待确认 1 笔")
        #expect(FundPresentation.pendingBadge(sampleFund(pending: [item, item])) == "待确认 2 笔")
        #expect(FundPresentation.pendingBadge(sampleFund(pending: [])) == nil)
    }

    @Test("汇总卡：总市值带人民币符号，两行收益带号，净值日")
    func summary() {
        let summary = sampleSummary(value: 30042.23, daily: 210.49, totalReturn: -2162.23, navDate: "2026-12-07")
        #expect(FundPresentation.totalValue(summary) == "¥30,042.23")
        #expect(FundPresentation.dailyLine(summary) == "当日收益 +210.49")
        #expect(FundPresentation.totalLine(summary) == "累计收益 -2,162.23")
        #expect(FundPresentation.navDateLine(summary) == "净值日 2026-12-07")
        #expect(FundPresentation.navDateLine(sampleSummary(navDate: nil)) == nil)
    }

    @Test("没有持仓、只剩归档时说明下面是历史汇总；没有净值日再补一句")
    func historyOnlyNote() {
        let archived = [sampleArchived()]
        let withNav = samplePayload(funds: [], archived: archived, summary: sampleSummary(navDate: "2026-12-07"))
        #expect(FundPresentation.historyOnlyNote(withNav) == "当前没有在持仓的基金；以下为历史汇总。")
        let withoutNav = samplePayload(funds: [], archived: archived, summary: sampleSummary(navDate: nil))
        #expect(FundPresentation.historyOnlyNote(withoutNav) == "当前没有在持仓的基金；以下为历史汇总，尚无净值日。")
        #expect(FundPresentation.historyOnlyNote(samplePayload(funds: [sampleFund()], archived: archived)) == nil)
        #expect(FundPresentation.historyOnlyNote(samplePayload(funds: [], archived: [])) == nil)
    }

    @Test("排序项的名字，以及正在用的那一项后面的方向箭头")
    func sortTitles() {
        let current = FundSort(field: .daily, desc: true)
        #expect(FundPresentation.sortTitle(.value, current: current) == "市值")
        #expect(FundPresentation.sortTitle(.daily, current: current) == "日收益 ↓")
        #expect(FundPresentation.sortTitle(.daily, current: current.next(.daily)) == "日收益 ↑")
        #expect(FundPresentation.sortTitle(.totalReturn, current: current) == "总收益")
    }
}
