import Foundation
import Testing

@testable import ToolBinance

/// 数量与止盈金额的网格对齐 Web 的 `qty.ts`：数量一律是 0.1 张的整数倍，而且是「干净」的 0.1 的整数倍，
/// 不带 0.30000000000000004 这类浮点噪声；这样请求里的数字才能原样写成云服务认得的十进制。
struct BinanceQuantityTests {
    @Test("上限向下收到 0.1 张：8.25 是 8.2，1.02 是 1，整数倍的不会被二进制误差吃掉一格")
    func floorsTheLimit() {
        #expect(BinanceQuantity.floorMax(8.25) == 8.2)
        #expect(BinanceQuantity.floorMax(1.02) == 1)
        #expect(BinanceQuantity.floorMax(0.09) == 0)
        #expect(BinanceQuantity.floorMax(8.2) == 8.2)
        for tenths in 1...2000 {
            let limit = Double(tenths) / 10
            #expect(BinanceQuantity.floorMax(limit) == limit)
        }
    }

    @Test("算出来的上限带着浮点噪声也不会少一格：0.1 + 0.7 是 0.7999999999999999，仍是 0.8")
    func ignoresNoiseInTheLimit() {
        #expect(BinanceQuantity.floorMax(0.1 + 0.7) == 0.8)
        #expect(BinanceQuantity.floorMax(0.1 + 4.1) == 4.2)
        #expect(BinanceQuantity.floorMax(0.1 + 0.2) == 0.3)
    }

    @Test("数量收进上下限，也收到网格上")
    func snapsWithinBounds() {
        #expect(BinanceQuantity.snap(8.35, lower: 0.1, upper: 8.2) == 8.2)
        #expect(BinanceQuantity.snap(0.04, lower: 0.1, upper: 8) == 0.1)
        #expect(BinanceQuantity.snap(0.26, lower: 0.1, upper: 8) == 0.3)
        #expect(BinanceQuantity.snap(0.30000000000000004, lower: 0.1, upper: 8) == 0.3)
        #expect(BinanceQuantity.snap(3, lower: 0.1, upper: 8) == 3)
    }

    @Test("止盈金额的上限收到分：每张 10 美元，持仓与本次的张数都算")
    func computesTheMaxProfit() {
        #expect(BinanceQuantity.maxProfit(totalLots: 1.3, perLot: 10) == 13)
        #expect(BinanceQuantity.maxProfit(totalLots: 5, perLot: 10) == 50)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1, perLot: 10) == 1)
    }

    @Test("张数相加带着浮点噪声（0.1 + 0.2 是 0.30000000000000004）也收到整分")
    func roundsNoisyLots() {
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 0.2, perLot: 10) == 3)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 0.7, perLot: 10) == 8)
        #expect(BinanceQuantity.maxProfit(totalLots: 0.1 + 1.1, perLot: 10) == 12)
    }

    @Test("步长与下限是 0.1 张：和 Web 的 `QTY_MIN`、`QTY_STEP` 一致")
    func constants() {
        #expect(BinanceQuantity.minimum == 0.1)
        #expect(BinanceQuantity.step == 0.1)
    }
}
