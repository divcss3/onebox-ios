import Foundation

/// BinanceTakeProfit 是止盈价滑块的算术，口径逐条对应 Web 的 `tp.ts`。
/// 价格一律换成整数美分来算：美元小数在浮点数里累加会出噪声，而发给云服务的价格要是精确的十进制文本。
public enum BinanceTakeProfit {
    /// step 是滑块的步长（美元）；价格落在 0.5 的整数倍上，而不是「现价 + 0.5 的整数倍」：
    /// 这样现价每跳一下，已经选好的价格不会跟着挪（只是可选的范围随现价平移）。
    public static let step = 0.5
    static let stepCents = 50
    /// 止盈价离现价最近 0.2、最远 10 美元；两端各自收进 0.5 的整数倍，所以实际的最近一格离现价 0.2 到 0.7 美元。
    static let nearCents = 20
    static let farCents = 1000

    /// PriceRange 是可选的止盈价，单位美分；两端都在 0.5 美元的整数倍上。
    public struct PriceRange: Sendable, Equatable {
        public let lo: Int
        public let hi: Int

        /// isSingle 为真时只有一个价格可选：滑块没有可拖的范围。
        public var isSingle: Bool { lo == hi }

        /// clamp 把 `cents` 收进可选的范围。
        public func clamp(_ cents: Int) -> Int {
            min(hi, max(lo, cents))
        }
    }

    /// toCents 把页面上读到的价格换成美分；先四舍五入，免得 0.29 * 100 变成 28.999999999999996。
    /// 不是有限数字或大得离谱的价格当作没有价格（0）：整数转换遇到它们会直接崩溃。
    public static func toCents(_ price: Double) -> Int {
        let cents = (price * 100).rounded()
        guard cents.isFinite, abs(cents) < 1e15 else { return 0 }
        return Int(cents)
    }

    /// nearestStep 是离 `cents` 最近的一格（0.5 美元的整数倍）。
    public static func nearestStep(_ cents: Int) -> Int {
        Int((Double(cents) / Double(stepCents)).rounded()) * stepCents
    }

    /// centsText 把美分写成十进制文本（61880 → "618.80"），云服务按它精确解析。
    public static func centsText(_ cents: Int) -> String {
        let whole = Int((Double(cents) / 100).rounded(.down))
        let fraction = String(cents % 100)
        return "\(whole)." + String(repeating: "0", count: max(0, 2 - fraction.count)) + fraction
    }

    /// range 是 `side` 方向的止盈价能选哪些：多头在现价之上 0.2 到 10 美元，空头在现价之下 0.2 到 10 美元（两端收进 0.5 的整数倍），
    /// 并且必须在开仓均价盈利的一侧（多头严格高于均价，空头严格低于），否则云服务会拒绝，那样的止盈价也只会锁定亏损。
    /// 没有一个价格同时满足两头（持仓亏得比滑块够得着的还多）时是 nil。
    public static func range(side: BinanceSide, last: Double, entry: Double) -> PriceRange? {
        let now = toCents(last)
        let cost = toCents(entry)
        let range: PriceRange =
            switch side {
            case .long:
                PriceRange(
                    lo: max(ceilStep(now + nearCents), floorStep(cost) + stepCents), hi: floorStep(now + farCents))
            case .short:
                PriceRange(
                    lo: ceilStep(now - farCents), hi: min(floorStep(now - nearCents), ceilStep(cost) - stepCents))
            }
        return range.lo <= range.hi ? range : nil
    }

    private static func ceilStep(_ cents: Int) -> Int {
        Int((Double(cents) / Double(stepCents)).rounded(.up)) * stepCents
    }

    private static func floorStep(_ cents: Int) -> Int {
        Int((Double(cents) / Double(stepCents)).rounded(.down)) * stepCents
    }
}
