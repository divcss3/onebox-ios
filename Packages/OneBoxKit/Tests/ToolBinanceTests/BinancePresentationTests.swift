import Foundation
import Testing

@testable import ToolBinance

/// 行情卡、持仓与挂单的字，对应 Web 的 `MarketCard.test.ts`、`PositionDetails.test.ts`、`EntryPanel.test.ts`、`SideCard.test.ts`。
struct BinanceMarketPresentationTests {
    @Test("最新价写大，两位小数；不摆买一卖一和标记价")
    func lastPrice() {
        let card = BinanceMarketPresentation(makeState(market: BinanceMarket(last: 612.4)))
        #expect(card.last == "612.40")
    }

    @Test("名字、持仓模式与杠杆：永续合约 · 双向持仓 · 全仓 5 倍")
    func contractLine() {
        let card = BinanceMarketPresentation(makeState(symbol: "QQQUSDT", leverage: 5))
        #expect(card.symbol == "QQQUSDT")
        #expect(card.contract == "永续合约 · 双向持仓 · 全仓 5 倍")
        #expect(BinanceMarketPresentation(makeState(symbol: "ETHUSDT")).symbol == "ETHUSDT", "合约名取云服务给的，不是写死的")
    }

    @Test("云服务报什么保证金模式就写什么", arguments: [("cross", "全仓 5 倍"), ("isolated", "逐仓 5 倍")])
    func marginMode(margin: String, words: String) {
        #expect(BinanceMarketPresentation(makeState(margin: margin)).contract.hasSuffix(words))
    }

    @Test("旧版云服务不说保证金模式，当时它只有逐仓一种")
    func oldServicesMeantIsolated() {
        #expect(BinanceMarketPresentation(makeState(margin: nil)).contract == "永续合约 · 双向持仓 · 逐仓 5 倍")
    }

    @Test("账户里有多少、能用多少")
    func account() {
        let card = BinanceMarketPresentation(makeState(account: BinanceAccount(wallet: 1012.5, available: 980.25)))
        #expect(card.account == "账户余额 1,012.50 美元，可用 980.25 美元")
    }

    @Test("还没有行情就明说，不写一串零；也没有余额那一行")
    func noQuoteYet() {
        let card = BinanceMarketPresentation(makeState(market: nil, account: nil))
        #expect(card.last == nil)
        #expect(card.account == nil)
    }

    @Test("数据断了就提醒，免得屏幕上的价格被当成实时的；新鲜时不吭声")
    func staleFlag() {
        #expect(BinanceMarketPresentation(makeState(stale: true)).isStale)
        #expect(!BinanceMarketPresentation(makeState(stale: false)).isStale)
    }
}

struct BinancePositionPresentationTests {
    private func details(_ position: BinancePosition, leverage: Int = 5) -> BinancePositionPresentation {
        BinancePositionPresentation(position, leverage: leverage)
    }

    @Test("持仓均价、当前价、数量与强平价")
    func fourFigures() {
        let shown = details(makePosition(qty: 4, entry: 612.34, mark: 614.1, liquidation: 495.2))
        #expect(shown.entryPrice == "612.34")
        #expect(shown.markPrice == "614.10")
        #expect(shown.quantity == "4 张")
        #expect(shown.liquidation == "495.20")
    }

    @Test("浮动盈亏写在标题右侧：带号的美元，涨红跌绿")
    func profitAndLoss() {
        let gain = details(makePosition(unrealized: 7.04))
        #expect(gain.pnl == "+$7.04")
        #expect(gain.pnlTone == .rise)
        let loss = details(makePosition(unrealized: -3.5))
        #expect(loss.pnl == "-$3.50")
        #expect(loss.pnlTone == .fall)
        let flat = details(makePosition(unrealized: 0.004))
        #expect(flat.pnl == "$0.00")
        #expect(flat.pnlTone == .neutral)
    }

    @Test("币安没给出强平价（价格是 0）：写一个破折号，比写 0.00 诚实")
    func noLiquidationPrice() {
        #expect(details(makePosition(liquidation: 0)).liquidation == "—")
    }

    @Test("强平价高得价格永远碰不到（QQQ 到不了 10 万）：写两个短横线，与「币安没给」区分")
    func impossibleLiquidation() {
        #expect(details(makePosition(liquidation: 26_938_087.74)).liquidation == "--")
        #expect(details(makePosition(liquidation: 100_000.01)).liquidation == "--")
    }

    @Test("界线是「大于 10 万」：正好 10 万还是一个能显示的价格")
    func limitIsExclusive() {
        #expect(details(makePosition(liquidation: 100_000)).liquidation == "100,000.00")
    }

    @Test("不是 OneBox 开的持仓要说明，数字照常给：人要靠它们去币安 App 里处理")
    func unmanaged() {
        let shown = details(makePosition(managed: false, tpUSD: 0, tp: nil))
        #expect(shown.isUnmanaged)
        #expect(shown.entryPrice == "612.34")
        #expect(!details(makePosition()).isUnmanaged)
    }

    @Test("进度条跟着杠杆走")
    func gaugeUsesTheLeverage() {
        let shown = details(makePosition(qty: 2, entry: 600, unrealized: -60), leverage: 10)
        #expect(shown.gauge?.fraction == 0.5)
    }
}

struct BinanceEntryPresentationTests {
    @Test("挂单一句话：方向、数量、挂单价、成交进度、挂了多久")
    func entryLine() {
        let line = BinanceEntryPresentation(makeEntry(side: .long, qty: 4, filled: 1, price: 612.34, ageSec: 12)).line
        #expect(line == "做多 4 张，挂在 612.34，已成交 1 / 4，已挂 12 秒。")
    }

    @Test("空头写做空，零碎的数量不带多余的零")
    func shortWithFractions() {
        let line = BinanceEntryPresentation(makeEntry(side: .short, qty: 0.5, filled: 0.3, price: 1234.5, ageSec: 0))
            .line
        #expect(line == "做空 0.5 张，挂在 1,234.50，已成交 0.3 / 0.5，已挂 0 秒。")
    }

    @Test("币安没有明确回应的单是核实中，别的不是")
    func verifying() {
        #expect(BinanceEntryPresentation(makeEntry(status: "verifying")).isVerifying)
        #expect(!BinanceEntryPresentation(makeEntry(status: "working")).isVerifying)
    }
}

struct BinanceSidePresentationTests {
    @Test("有持仓：标题是「多头持仓」，空头一样")
    func holdingTitles() {
        #expect(BinanceSidePresentation(side: .long, state: holdingState(side: .long)).title == "多头持仓")
        #expect(BinanceSidePresentation(side: .short, state: holdingState(side: .short)).title == "空头持仓")
    }

    @Test("没持仓、没挂单：标题是「开仓」；只有挂单、还没成交：「挂单中」")
    func emptyAndPendingTitles() {
        let state = pendingState(side: .long)
        #expect(BinanceSidePresentation(side: .long, state: state).title == "多头挂单中")
        #expect(BinanceSidePresentation(side: .short, state: state).title == "空头开仓")
    }

    @Test("持仓上还挂着加仓单：卡片上露出一句，折叠起来之后排着队的单也不会不见")
    func entryNote() {
        let both = makeState(
            long: makeSide(position: makePosition(), entry: makeEntry(qty: 4, filled: 1.5)))
        let card = BinanceSidePresentation(side: .long, state: both)
        #expect(card.entryNote == "加仓单还没成交完：已成交 1.5 / 4，展开「详情与加仓」可以查看和撤销。")
        #expect(card.entry != nil)
        #expect(BinanceSidePresentation(side: .long, state: holdingState()).entryNote == nil)
    }

    @Test("只有挂单、没有持仓：不写那句提示，挂单本身就在卡片上")
    func pendingWithoutAPositionHasNoNote() {
        let card = BinanceSidePresentation(side: .long, state: pendingState())
        #expect(card.entryNote == nil)
        #expect(card.entry != nil)
        #expect(card.position == nil)
    }

    @Test("不是 OneBox 开的持仓：详情里说不能在上面下单，原因是云服务给的话")
    func unmanagedExplanation() {
        let reason = "账户里有一个不是 OneBox 开的多头仓位：云服务不会替它挂止盈单，请先在币安 App 里处理掉"
        // 开仓那一条故意写成别的话：页面引用的是「加仓」被拒绝的原因，那才是这个持仓上唯一可能的下单。
        let actions = BinanceActions(
            open: BinanceAction(allowed: false, reason: "多头已经有持仓"),
            add: BinanceAction(allowed: false, reason: reason),
            cancel: BinanceAction(allowed: false), tp: BinanceAction(allowed: false, reason: reason))
        let state = makeState(
            long: makeSide(position: makePosition(managed: false, tpUSD: 0, tp: nil), actions: actions))
        let card = BinanceSidePresentation(side: .long, state: state)
        #expect(card.unmanagedTitle == "不能在这个多头持仓上下单")
        #expect(card.unmanagedReason == reason)
    }

    @Test("不是 OneBox 开的持仓上又挂着单：先管挂单，不写不能下单")
    func unmanagedWithAnEntryShowsTheEntry() {
        let state = makeState(long: makeSide(position: makePosition(managed: false), entry: makeEntry()))
        let card = BinanceSidePresentation(side: .long, state: state)
        #expect(card.unmanagedTitle == nil)
        #expect(card.entry != nil)
    }

    @Test("方向卡片里的进度条用账户的杠杆：10 倍下占用 120 美元，亏 60 是一半")
    func gaugeFollowsTheAccountLeverage() {
        let held = makeSide(position: makePosition(qty: 2, entry: 600, unrealized: -60))
        let card = BinanceSidePresentation(side: .long, state: makeState(leverage: 10, long: held))
        #expect(card.position?.gauge?.fraction == 0.5)
    }

    @Test("OneBox 开的持仓没有这一段")
    func managedHasNoExplanation() {
        let card = BinanceSidePresentation(side: .long, state: holdingState())
        #expect(card.unmanagedTitle == nil)
        #expect(card.unmanagedReason == nil)
    }
}
