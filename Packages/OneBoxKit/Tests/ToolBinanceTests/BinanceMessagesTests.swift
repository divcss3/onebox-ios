import Testing

@testable import ToolBinance

/// 带数字或名字的几句话（`static func` 模板）：固定的句子由 `scripts/ios-app-strings.test.mjs` 对着 Web 守着，模板只能在这里守。
struct BinanceMessagesTests {
    @Test("读失败的说明：原因、会自动重试；手里有旧数据时再说它不能用来下单")
    func failure() {
        #expect(BinanceMessages.failure("币安服务暂时读不出状态", hasData: false) == "币安服务暂时读不出状态，会继续自动重试")
        #expect(
            BinanceMessages.failure("币安服务暂时读不出状态", hasData: true)
                == "币安服务暂时读不出状态，会继续自动重试；下面是最后一次读到的数据，暂时不能下单")
    }

    @Test("详情里的小标题：加仓挂单中、不能在这个持仓上下单")
    func headings() {
        #expect(BinanceMessages.addPendingTitle("多头") == "多头加仓挂单中")
        #expect(BinanceMessages.unmanagedTitle("空头") == "不能在这个空头持仓上下单")
    }

    @Test("下单表单上的话：加仓小标题、数量一行的说明、按钮上的字")
    func orderForm() {
        #expect(BinanceMessages.addTitle("多头") == "多头加仓")
        #expect(BinanceMessages.quantityReadout(max: "8.5") == " 张，最多 8.5（1 张 = 1 QQQ）")
        #expect(BinanceMessages.startOpen("做多") == "做多挂单")
        #expect(BinanceMessages.startAdd("空头") == "空头加仓挂单")
        #expect(BinanceMessages.confirmOpen(label: "做多", qty: "1", amount: "5.0", price: nil) == "确认做多 1 张，盈 5.0 美元平仓")
        #expect(
            BinanceMessages.confirmOpen(label: "做多", qty: "1", amount: "5.0", price: "600.10")
                == "确认做多 1 张，盈 5.0 美元平仓，挂单价 600.10")
        #expect(BinanceMessages.confirmAdd(name: "多头", qty: "2", price: nil) == "确认多头加仓 2 张")
    }

    @Test("调整止盈价上的话：按钮、当前价格、离现价多远")
    func takeProfit() {
        #expect(BinanceMessages.tpApplyTo("618.50") == "改止盈价为 618.50")
        #expect(BinanceMessages.tpCurrent("616.09") == "当前 616.09")
        #expect(BinanceMessages.tpGap(side: .long, distance: "4.70") == "高于现价 4.70")
        #expect(BinanceMessages.tpGap(side: .short, distance: "5.70") == "低于现价 5.70")
    }

    @Test("操作成功的提示：写明哪一边、哪一件事")
    func results() {
        #expect(BinanceMessages.opened("多头") == "已挂出多头开仓单")
        #expect(BinanceMessages.added("空头") == "已挂出空头加仓单")
        #expect(BinanceMessages.cancelled("多头") == "已撤销多头挂单")
        #expect(BinanceMessages.tpChanged(name: "空头", price: "608.50") == "已把空头的止盈价改为 608.50")
        #expect(BinanceMessages.closed("空头") == "已挂出空头平仓单")
    }

    @Test("止盈单的状态说明：缺失、失败")
    func protectNotes() {
        #expect(BinanceMessages.protectMissingAt("616.09").contains("616.09"))
        #expect(BinanceMessages.protectFailedWith("币安拒绝了") == "挂单失败：币安拒绝了，会自动重试")
    }

    @Test("K 线读失败的说明：原因夹在中间，并说会自动重试")
    func klineFailure() {
        #expect(BinanceMessages.klineFailure("云服务暂时没有回应") == "K 线暂时读不到：云服务暂时没有回应；每隔几秒会自动重试。")
    }

    @Test("读屏软件读到的图：这一屏是哪一段")
    func klineShowing() {
        #expect(
            BinanceMessages.klineShowing(from: "12-08 03:45", to: "12-08 18:30") == "图上是 12-08 03:45 到 12-08 18:30")
    }

    @Test("金叉死叉订阅上的话：开关旁写明是哪个周期")
    func cross() {
        #expect(BinanceMessages.crossLabel("15分") == "订阅金叉死叉（15分）")
    }
}
