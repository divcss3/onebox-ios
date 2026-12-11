import Foundation
import OneBoxCore

/// AgentUsageFormat 把用量写成人读的样子，逐条对应 Web 的 `usage.ts`。
enum AgentUsageFormat {
    /// totalTokens 是一段用量一共多少 Token：输入加输出（缓存命中的部分已经算在输入里）。
    static func totalTokens(_ usage: AgentUsageTotals) -> Int {
        usage.input + usage.output
    }

    /// cacheHitRate 是缓存命中率（0 到 1）：输入里命中缓存的比例。一个输入都没有时谈不上比例，是 nil。
    static func cacheHitRate(_ usage: AgentUsageTotals) -> Double? {
        usage.input > 0 ? Double(usage.cached) / Double(usage.input) : nil
    }

    /// formatTokens 写 Token 数：「8,976」「1.23 万」「4.5 亿」，大了就用万和亿，一眼读得出量级。
    static func formatTokens(_ count: Double) -> String {
        guard count.isFinite, count > 0 else { return "0" }
        if count < 10_000 {
            return Format.grouped(count.rounded(.toNearestOrAwayFromZero), minFraction: 0, maxFraction: 0)
        }
        return count < 100_000_000 ? "\(trimmed(count / 10_000)) 万" : "\(trimmed(count / 100_000_000)) 亿"
    }

    static func formatTokens(_ count: Int) -> String {
        formatTokens(Double(count))
    }

    /// formatPercent 写成「97.0%」；没有比例（nil）写一个破折号。
    static func formatPercent(_ rate: Double?) -> String {
        guard let rate else { return Format.noFigure }
        return "\(Format.toFixed(rate * 100, 1))%"
    }

    /// formatCost 写金额（元）：「¥0.0004」，越小多留几位，免得一轮只有几厘钱却显示成 ¥0.00。
    static func formatCost(_ yuan: Double) -> String {
        guard yuan.isFinite, yuan > 0 else { return "¥0" }
        if yuan < 0.0001 { return "<¥0.0001" }
        if yuan < 0.01 { return "¥\(Format.toFixed(yuan, 4))" }
        return yuan < 1 ? "¥\(Format.toFixed(yuan, 3))" : "¥\(Format.toFixed(yuan, 2))"
    }

    /// formatBalance 写账户总余额，带上币种的符号（没有符号的币种写代码）。
    static func formatBalance(_ balance: AgentBalance) -> String {
        "\(currencySigns[balance.currency] ?? "\(balance.currency) ")\(balance.total)"
    }

    private static let currencySigns = ["CNY": "¥", "USD": "$"]

    /// trimmed 保留最多两位小数并去掉多余的零：12345 万写成 1.23，20000 写成 2（对应 JS 的 `String(Number(x.toFixed(2)))`）。
    private static func trimmed(_ value: Double) -> String {
        var text = Format.toFixed(value, 2)
        guard text.contains(".") else { return text }
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
