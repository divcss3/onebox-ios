import Foundation

/// BinanceQuantity 是下单数量与止盈金额的网格，口径逐条对应 Web 的 `qty.ts`。
/// 数量写进请求时是十分之一张的整数倍，所以一律先收到网格上：带着浮点噪声的数（0.30000000000000004）不能发给云服务。
/// 运算的先后顺序也照 Web 来，两端对同一个数收到同一格。
public enum BinanceQuantity {
    /// minimum 是下单数量的下限，也是网格的步长：0.1 张。
    public static let minimum = 0.1
    public static let step = 0.1

    /// floorMax 把云服务给出的上限向下收到 0.1 张的网格：乘十之后加一个极小量再取整，免得 8.2 这类数被二进制误差吃掉一格。
    public static func floorMax(_ maxQty: Double) -> Double {
        (maxQty * 10 + 1e-9).rounded(.down) / 10
    }

    /// snap 把数量收到 0.1 张的网格上，再收进 `lower...upper`。
    public static func snap(_ value: Double, lower: Double, upper: Double) -> Double {
        Swift.min(upper, Swift.max(lower, (value * 10).rounded() / 10))
    }

    /// maxProfit 是止盈金额的上限：持仓加本次的张数，乘每张的上限，收到分。
    public static func maxProfit(totalLots: Double, perLot: Double) -> Double {
        (totalLots * perLot * 100).rounded() / 100
    }
}
