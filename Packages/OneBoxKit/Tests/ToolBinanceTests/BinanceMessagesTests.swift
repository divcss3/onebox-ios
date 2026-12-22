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
        #expect(BinanceMessages.manualCloseTitle("QQQ") == "平仓 · QQQ")
        #expect(BinanceMessages.stopLossTitle("QQQ") == "设置止损价 · QQQ")
        #expect(BinanceMessages.stopLossSaved == "已设置止损价")
        #expect(BinanceMessages.stopLossCleared == "已清除止损价")
        #expect(BinanceMessages.priceTooPrecise(2) == "价格最多 2 位小数")
        #expect(BinanceMessages.expandDetails == "展开详情")
        #expect(BinanceMessages.collapseDetails == "收起详情")
    }

    @Test func sessionLabels() {
        #expect(BinanceMessages.sessionLabel("PRE_MARKET") == "盘前")
        #expect(BinanceMessages.sessionLabel("REGULAR") == "盘中")
        #expect(BinanceMessages.sessionLabel("AFTER_MARKET") == "盘后")
        #expect(BinanceMessages.sessionLabel("OVERNIGHT") == "暗盘")
        #expect(BinanceMessages.sessionLabel("NO_TRADING") == "休市")
        #expect(BinanceMessages.sessionLabel(nil) == "")
        #expect(BinanceMessages.sessionLabel("SOMETHING_ELSE") == "")
    }
}
