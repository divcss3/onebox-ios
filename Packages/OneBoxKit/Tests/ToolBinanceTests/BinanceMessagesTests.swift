import Testing

@testable import ToolBinance

struct BinanceMessagesTests {
    @Test func failureText() {
        #expect(BinanceMessages.failure("原因", hasData: false) == "原因，会继续自动重试")
        #expect(
            BinanceMessages.failure("原因", hasData: true)
                == "原因，会继续自动重试；下面是最后一次读到的数据，暂时不能下单")
    }

    @Test func fixedLabels() {
        #expect(BinanceMessages.buyLong == "买入做多 (Maker)")
        #expect(BinanceMessages.longBadge == "多")
        #expect(BinanceMessages.shortBadge == "空")
        #expect(BinanceMessages.offsetChip("1.50") == "平仓偏移 ±1.50")
        #expect(BinanceMessages.perpetual("BTCUSDT") == "BTCUSDT 永续")
        #expect(BinanceMessages.lastLabel == "最新价")
        #expect(BinanceMessages.fundingFeeLabel == "资金费")
        #expect(BinanceMessages.fundingRateLabel == "资金费率")
        #expect(BinanceMessages.nextFundingLabel == "下次资金费")
        #expect(BinanceMessages.estimatedFundingLabel == "预估资金费")
        #expect(BinanceMessages.stopLossSaved == "已设置止损价")
        #expect(BinanceMessages.stopLossHint.contains("0.25 美元"))
        #expect(BinanceMessages.orderGaugeLabel == "委托进度")
        #expect(BinanceMessages.stopLossCleared == "已清除止损价")
        #expect(BinanceMessages.priceTooPrecise(2) == "价格最多 2 位小数")
        #expect(BinanceMessages.expandDetails == "展开详情")
        #expect(BinanceMessages.collapseDetails == "收起详情")
        #expect(BinanceMessages.expandRemainingPairs(1) == "展开其余 1 个标的")
        #expect(BinanceMessages.collapsePairs == "收起")
        #expect(BinanceMessages.klineCardTime == "时间")
        #expect(BinanceMessages.klineCardChangePercent == "涨跌幅")
        #expect(BinanceMessages.klineCardQuoteVolume == "额")
    }

    @Test func sessionLabels() {
        #expect(BinanceMessages.sessionLabel("PRE_MARKET") == "盘前")
        #expect(BinanceMessages.sessionLabel("PRE_OPEN") == "盘前")
        #expect(BinanceMessages.sessionLabel("REGULAR") == "盘中")
        #expect(BinanceMessages.sessionLabel("LUNCH_BREAK") == "午休")
        #expect(BinanceMessages.sessionLabel("CLOSING_AUCTION") == "收盘竞价")
        #expect(BinanceMessages.sessionLabel("AFTER_MARKET") == "盘后")
        #expect(BinanceMessages.sessionLabel("AFTER_CLOSE") == "已收盘")
        #expect(BinanceMessages.sessionLabel("OVERNIGHT") == "暗盘")
        #expect(BinanceMessages.sessionLabel("NO_TRADING") == "休市")
        #expect(BinanceMessages.sessionLabel(nil) == "")
        #expect(BinanceMessages.sessionLabel("SOMETHING_ELSE") == "")
    }
}
