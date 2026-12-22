import Foundation

/// BinanceStatsMessages 是顶部总余额卡里收益区域的固定中文，与 Web 的 `BalanceCard.vue` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，措辞同样照抄 Web。
public enum BinanceStatsMessages {
    public static let todayIncome = "今日收益"
    /// pending 是账本还没开始记账时统计的位置：不画 0，一排零会被当成「今天没赚没亏」。
    public static let pending = "收益统计还在准备：OneBox 读到第一批收入流水之后就会显示。"

    public static let todayLabel = "今日"
    public static let monthLabel = "本月"
    public static let yearLabel = "本年"
    public static let totalLabel = "累计"
}
