import Foundation
import Testing

@testable import ToolAgent

/// 向量抄自 Web 的 `usage.test.ts`：两端写出来的用量一个字都不能差。
struct AgentUsageFormatTests {
    private func totals(input: Int = 0, cached: Int = 0, output: Int = 0) -> AgentUsageTotals {
        AgentUsageTotals(input: input, cached: cached, output: output)
    }

    // MARK: 合计

    @Test("一次调用的 Token 是输入加输出：缓存命中的部分已经算在输入里")
    func countsInputPlusOutput() {
        #expect(AgentUsageFormat.totalTokens(totals(input: 8972, cached: 8704, output: 2)) == 8974)
        #expect(AgentUsageFormat.totalTokens(.none) == 0)
    }

    @Test("缓存命中率是输入里命中的比例；一个输入都没有时没有比例")
    func cacheHitRate() {
        #expect(AgentUsageFormat.cacheHitRate(totals(input: 8000, cached: 6000, output: 1)) == 0.75)
        #expect(AgentUsageFormat.cacheHitRate(totals(input: 100, cached: 0, output: 1)) == 0)
        #expect(AgentUsageFormat.cacheHitRate(.none) == nil)
    }

    // MARK: 写法

    @Test(
        "Token 数：一万以内写千分位，一万起用万，一亿起用亿，最多两位小数、去掉多余的零",
        arguments: [
            (0.0, "0"), (8976, "8,976"), (9999, "9,999"), (10_000, "1 万"), (12_345, "1.23 万"),
            (123_456, "12.35 万"), (99_999_999, "10000 万"), (100_000_000, "1 亿"), (123_456_789, "1.23 亿"),
        ])
    func formatsTokens(count: Double, text: String) {
        #expect(AgentUsageFormat.formatTokens(count) == text)
    }

    @Test("不是个数的东西不写成胡话")
    func tokensRefuseNonsense() {
        #expect(AgentUsageFormat.formatTokens(Double.nan) == "0")
        #expect(AgentUsageFormat.formatTokens(Double.infinity) == "0")
        #expect(AgentUsageFormat.formatTokens(-5.0) == "0")
    }

    @Test("百分比留一位小数；没有比例写破折号")
    func formatsPercent() {
        #expect(AgentUsageFormat.formatPercent(0.9701) == "97.0%")
        #expect(AgentUsageFormat.formatPercent(1) == "100.0%")
        #expect(AgentUsageFormat.formatPercent(0) == "0.0%")
        #expect(AgentUsageFormat.formatPercent(nil) == "—")
    }
}
