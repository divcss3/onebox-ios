import Foundation

/// BinanceGauge 是持仓卡片上的盈亏进度条，逐条对应 Web 的 `gauge.ts`。
public struct BinanceGauge: Sendable, Equatable {
    public enum Tone: Sendable, Equatable {
        /// rise 是盈利，红色；fall 是亏损，绿色，和全站涨红跌绿一致。
        case rise, fall
    }

    public let tone: Tone
    /// fraction 是填充比例，0 到 1。
    public let fraction: Double
    /// text 是一句话，给读屏软件用。
    public let text: String

    /// of 算一个持仓的进度条：盈利时是离止盈目标走了多远，亏损时是占用保证金亏掉了多少，越界的收在满格；
    /// 算不出分母（没有止盈目标，或开仓价、杠杆不是正常的数）就没有进度可画，返回 nil。
    public static func of(_ position: BinancePosition, leverage: Int) -> BinanceGauge? {
        let pnl = position.unrealized
        guard pnl.isFinite else { return nil }
        return pnl < 0 ? loss(position, lost: -pnl, leverage: leverage) : profit(position, pnl: pnl)
    }

    private static func profit(_ position: BinancePosition, pnl: Double) -> BinanceGauge? {
        // 不是 OneBox 开的持仓没有止盈目标，云服务也不替它挂单。
        let target = position.managed ? position.tpUSD : 0
        guard target.isFinite, target > 0 else { return nil }
        let fraction = clamp(pnl / target)
        let goal = BinanceFormat.money(target)
        return BinanceGauge(
            tone: .rise, fraction: fraction,
            text: pnl == 0
                ? "还没有盈亏，止盈目标 \(goal) 美元"
                : "盈利 \(BinanceFormat.money(pnl)) 美元，已到止盈目标 \(goal) 美元的 \(share(fraction))")
    }

    /// loss 拿这个持仓占用的保证金（开仓价 × 数量 ÷ 杠杆）当满格：云服务不挂止损，亏损没有止损位可比。
    /// 不用强平价：全仓下它取决于整个账户的余额，币安给的数字既远又不稳定，有时还是 0。
    /// 逐仓下满格就是强平；全仓下账户里的其他余额还会继续垫着，亏损会继续扩大，进度条停在满格不再增长。
    private static func loss(_ position: BinancePosition, lost: Double, leverage: Int) -> BinanceGauge? {
        let margin = position.entry * position.qty / Double(leverage)
        guard margin.isFinite, margin > 0 else { return nil }
        let fraction = clamp(lost / margin)
        return BinanceGauge(
            tone: .fall, fraction: fraction,
            text:
                "亏损 \(BinanceFormat.money(lost)) 美元，已到占用保证金（\(BinanceFormat.money(margin)) 美元）的 \(share(fraction))")
    }

    private static func share(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    private static func clamp(_ fraction: Double) -> Double {
        min(1, max(0, fraction))
    }
}
