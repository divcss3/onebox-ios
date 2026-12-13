import Foundation
import Testing

@testable import ToolBinance

/// 数量与止盈金额的网格对齐 Web 的 `qty.ts`：页面上的数量一律是 0.5 张的整数倍（0.5 在二进制浮点里是精确的，
/// 不带 0.30000000000000004 这类浮点噪声），请求里的数字才能原样写成云服务认得的十进制。
struct BinanceQuantityTests {
    @Test("上限向下收到 0.5 张：8.25 是 8，8.5 与 16.49 各自站在自己那一格，放不下一档的是 0")
    func floorsTheLimit() {
        #expect(BinanceQuantity.floorMax(8.25) == 8)
        #expect(BinanceQuantity.floorMax(8.5) == 8.5)
        #expect(BinanceQuantity.floorMax(16.49) == 16)
        #expect(BinanceQuantity.floorMax(1.02) == 1)
        #expect(BinanceQuantity.floorMax(0.4) == 0)
        for halves in 1...2000 {
            let limit = Double(halves) / 2
            #expect(BinanceQuantity.floorMax(limit) == limit)
        }
    }

    @Test("算出来的上限带着一点点浮点噪声也不会少一格：比 8 只小 1e-10 的数仍是 8")
    func ignoresNoiseInTheLimit() {
        #expect(BinanceQuantity.floorMax(8 - 1e-10) == 8)
        #expect(BinanceQuantity.floorMax(0.5 - 1e-10) == 0.5)
    }

    @Test("数量收进上下限，也收到 0.5 的网格上")
    func snapsWithinBounds() {
        #expect(BinanceQuantity.snap(8.35, lower: 0.5, upper: 8) == 8)
        #expect(BinanceQuantity.snap(1.2, lower: 0.5, upper: 8) == 1)
        #expect(BinanceQuantity.snap(1.3, lower: 0.5, upper: 8) == 1.5)
        #expect(BinanceQuantity.snap(0.1, lower: 0.5, upper: 8) == 0.5)
        #expect(BinanceQuantity.snap(3, lower: 0.5, upper: 8) == 3)
    }

    @Test("止盈金额的上限收到分：每张 10 美元，持仓与本次的张数都算")
    func computesTheMaxProfit() {
        #expect(BinanceQuantity.maxProfit(totalLots: 1.3, perLot: 10) == 13)
        #expect(BinanceQuantity.maxProfit(totalLots: 5, perLot: 10) == 50)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.5, perLot: 10) == 5)
    }

    @Test("持仓张数不一定在 0.5 的网格上（旧单留下的 0.1 档）：相加带着浮点噪声也收到整分")
    func roundsNoisyLots() {
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 0.2, perLot: 10) == 3)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 0.7, perLot: 10) == 8)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 1.1, perLot: 10) == 12)
    }

    @Test("步长与下限是 0.5 张：和 Web 的 `QTY_MIN`、`QTY_STEP` 一致")
    func constants() {
        #expect(BinanceQuantity.minimum == 0.5)
        #expect(BinanceQuantity.step == 0.5)
    }
}
