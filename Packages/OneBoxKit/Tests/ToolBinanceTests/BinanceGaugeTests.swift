import Foundation
import Testing

@testable import ToolBinance

/// 盈亏进度条逐条对应 Web 的 `gauge.test.ts`。
struct BinanceGaugeTests {
    // MARK: 盈利：离止盈目标走了多远

    @Test("赚了一半目标：半满，红色")
    func halfWayToTheTarget() {
        let gauge = BinanceGauge.of(makePosition(unrealized: 7.5, tpUSD: 15), leverage: 5)
        #expect(gauge?.tone == .rise)
        #expect(gauge?.fraction == 0.5)
    }

    @Test("用一句话说清：赚了多少、目标多少、走了多远")
    func profitText() {
        let gauge = BinanceGauge.of(makePosition(unrealized: 7.5, tpUSD: 15), leverage: 5)
        #expect(gauge?.text == "盈利 7.50 美元，已到止盈目标 15.00 美元的 50%")
    }

    @Test("止盈单还没成交就越过了目标：收在满格")
    func stopsAtFull() {
        let gauge = BinanceGauge.of(makePosition(unrealized: 20, tpUSD: 15), leverage: 5)
        #expect(gauge?.tone == .rise)
        #expect(gauge?.fraction == 1)
    }

    @Test("没有止盈目标就没有可比的东西")
    func noTarget() {
        #expect(BinanceGauge.of(makePosition(unrealized: 5, tpUSD: 0), leverage: 5) == nil)
    }

    @Test("不是 OneBox 开的持仓没有止盈目标，不管云服务给了什么数")
    func unmanagedHasNoTarget() {
        #expect(BinanceGauge.of(makePosition(unrealized: 5, managed: false, tpUSD: 15), leverage: 5) == nil)
    }

    @Test("盈利时与杠杆无关")
    func leverageIsIrrelevantInProfit() {
        #expect(BinanceGauge.of(makePosition(unrealized: 7.5, tpUSD: 15), leverage: 20)?.fraction == 0.5)
    }

    @Test("百分比四舍五入：三分之一是 33%，三分之二是 67%")
    func sharesRound() {
        #expect(BinanceGauge.of(makePosition(unrealized: 5, tpUSD: 15), leverage: 5)?.text.hasSuffix("的 33%") == true)
        #expect(BinanceGauge.of(makePosition(unrealized: 10, tpUSD: 15), leverage: 5)?.text.hasSuffix("的 67%") == true)
        #expect(
            BinanceGauge.of(makePosition(unrealized: 0.075, tpUSD: 15), leverage: 5)?.text.hasSuffix("的 1%") == true,
            "0.5% 进成 1%")
    }

    // MARK: 亏损：占用保证金亏掉了多少

    @Test("亏掉一半保证金：半满，绿色（多头 600 买入 2 张、5 倍杠杆，占用 240 美元）")
    func halfTheMarginIsGone() {
        let gauge = BinanceGauge.of(makePosition(side: .long, qty: 2, entry: 600, unrealized: -120), leverage: 5)
        #expect(gauge?.tone == .fall)
        #expect(gauge?.fraction == 0.5)
    }

    @Test("用一句话说清：亏了多少、占用保证金多少、走了多远")
    func lossText() {
        let gauge = BinanceGauge.of(makePosition(qty: 2, entry: 600, unrealized: -120), leverage: 5)
        #expect(gauge?.text == "亏损 120.00 美元，已到占用保证金（240.00 美元）的 50%")
    }

    @Test("空头同样算")
    func shortsAreMeasuredTheSame() {
        let gauge = BinanceGauge.of(makePosition(side: .short, qty: 2, entry: 600, unrealized: -60), leverage: 5)
        #expect(gauge?.tone == .fall)
        #expect(gauge?.fraction == 0.25)
    }

    @Test("跟着账户的杠杆走：10 倍占用 120 美元，亏 60 是一半")
    func followsTheLeverage() {
        #expect(BinanceGauge.of(makePosition(qty: 2, entry: 600, unrealized: -60), leverage: 10)?.fraction == 0.5)
    }

    @Test("亏得比保证金还多：收在满格")
    func lossStopsAtFull() {
        let gauge = BinanceGauge.of(makePosition(qty: 2, entry: 600, unrealized: -300), leverage: 5)
        #expect(gauge?.tone == .fall)
        #expect(gauge?.fraction == 1)
    }

    @Test("不需要强平价：全仓下它很远，或者没有")
    func liquidationPriceIsNotNeeded() {
        #expect(
            BinanceGauge.of(makePosition(qty: 2, entry: 600, unrealized: -120, liquidation: 0), leverage: 5)?.fraction
                == 0.5)
        #expect(
            BinanceGauge.of(makePosition(qty: 2, entry: 600, unrealized: -120, liquidation: 100), leverage: 5)?.fraction
                == 0.5)
    }

    @Test("杠杆或开仓价不能用时没有进度可画")
    func unusableDenominators() {
        #expect(BinanceGauge.of(makePosition(unrealized: -5), leverage: 0) == nil)
        #expect(BinanceGauge.of(makePosition(entry: 0, unrealized: -5), leverage: 5) == nil)
    }

    // MARK: 恰好是零

    @Test("恰好是零且有目标：空条，说还没有盈亏")
    func exactlyZero() {
        let gauge = BinanceGauge.of(makePosition(unrealized: 0, tpUSD: 15), leverage: 5)
        #expect(gauge?.tone == .rise)
        #expect(gauge?.fraction == 0)
        #expect(gauge?.text == "还没有盈亏，止盈目标 15.00 美元")
    }

    @Test("负零也是零")
    func negativeZero() {
        #expect(BinanceGauge.of(makePosition(unrealized: -0.0, tpUSD: 15), leverage: 5)?.text == "还没有盈亏，止盈目标 15.00 美元")
    }

    @Test("恰好是零又没有目标：没有可画的")
    func zeroWithoutATarget() {
        #expect(BinanceGauge.of(makePosition(unrealized: 0, tpUSD: 0), leverage: 5) == nil)
    }

    @Test("不是数的数什么也画不出来")
    func notNumbers() {
        #expect(BinanceGauge.of(makePosition(unrealized: .nan), leverage: 5) == nil)
        #expect(BinanceGauge.of(makePosition(unrealized: 5, tpUSD: .nan), leverage: 5) == nil)
        #expect(BinanceGauge.of(makePosition(unrealized: 5, tpUSD: .infinity), leverage: 5) == nil)
        #expect(BinanceGauge.of(makePosition(entry: .nan, unrealized: -5), leverage: 5) == nil)
    }
}
