import Foundation

/// BinanceQuantity 是下单数量与止盈金额的网格，口径逐条对应 Web 的 `qty.ts`。
/// 页面的数量滑块最小 0.5 张、步进 0.5：只给粗一点的档位，好在手机上拖；云服务本身仍认 0.1 的整数倍，所以这里不是它的限制。
/// 0.5 的倍数在二进制浮点里是精确的，乘除不会带出噪声；发给云服务的数量一律先收到网格上。
/// 运算的先后顺序也照 Web 来，两端对同一个数收到同一格。
public enum BinanceQuantity {
    /// minimum 是下单数量的下限，也是网格的步长：0.5 张。
    public static let minimum = 0.5
    public static let step = 0.5

    /// floorMax 把云服务给出的上限向下收到 0.5 张的网格：除以步长之后加一个极小量再取整，免得 8.5 这类数被二进制误差吃掉一格。
    /// 放不下一档时是 0。
    public static func floorMax(_ maxQty: Double) -> Double {
        (maxQty / step + 1e-9).rounded(.down) * step
    }

    /// snap 把数量收到 0.5 张的网格上，再收进 `lower...upper`。
    public static func snap(_ value: Double, lower: Double, upper: Double) -> Double {
        Swift.min(upper, Swift.max(lower, (value / step).rounded() * step))
    }

    /// maxProfit 是止盈金额的上限：张数乘每张的上限，收到分。
    public static func maxProfit(totalLots: Double, perLot: Double) -> Double {
        (totalLots * perLot * 100).rounded() / 100
    }
}
