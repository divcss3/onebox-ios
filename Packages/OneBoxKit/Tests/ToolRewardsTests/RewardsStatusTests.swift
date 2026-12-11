import Testing

@testable import ToolRewards

/// 运行结果词怎么翻成中文、用什么语气，逐条对应 Web 的 `status.test.ts`。
struct RewardsStatusTests {
    @Test(
        "每个已知的结果词都有中文说法和语气",
        arguments: [
            ("completed", "已完成", RewardsTone.success),
            ("partial", "部分完成", .warning),
            ("failed", "失败", .danger),
            ("interrupted", "被中断", .danger),
            ("cancelled", "已取消", .muted),
            ("skipped", "已跳过", .muted),
            ("running", "进行中", .muted),
            ("pending", "等待中", .muted),
        ])
    func knownStatuses(status: String, label: String, tone: RewardsTone) {
        #expect(RewardsStatus.describe(status) == StatusLook(label: label, tone: tone))
    }

    @Test("语气表与说法表是同一批键：新增一个状态不会只改一边")
    func theTwoTablesAgree() {
        #expect(RewardsMessages.statusLabels.count == 8)
    }

    @Test("不分大小写，也不管前后的空格")
    func ignoresCaseAndSurroundingSpaces() {
        #expect(RewardsStatus.describe("  Completed ").label == "已完成")
    }

    @Test("认不出的结果词原样留着，别让一行变空")
    func keepsAnUnknownStatus() {
        #expect(RewardsStatus.describe("Rate-Limited") == StatusLook(label: "rate-limited", tone: .muted))
    }

    @Test("太长的结果词截到 24 个字，免得撑坏一行")
    func cutsAnUnknownStatusThatIsTooLong() {
        #expect(RewardsStatus.describe(String(repeating: "x", count: 100)).label.count == 24)
    }

    @Test("空的结果词写「未知」")
    func saysUnknownForAnEmptyStatus() {
        #expect(RewardsStatus.describe("") == StatusLook(label: "未知", tone: .muted))
        #expect(RewardsStatus.describe("   ") == StatusLook(label: "未知", tone: .muted))
    }
}
