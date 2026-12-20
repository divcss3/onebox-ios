import Foundation
import OneBoxCore

/// AgentBanner 是 Codex 服务有问题时页面顶上的一条横幅。
struct AgentBanner: Equatable {
    let heading: String
    let text: String
}

/// AgentUsageSummary 是输入框上方那一行（或几行）用量：本会话的 Token 与缓存命中。逐条对应 Web 的 `UsageSummary.vue`。
struct AgentUsageSummary: Equatable {
    /// Segment 是一段文字：`id` 给界面做标识，`isWarning` 说明要不要用警示色（颜色之外文字本身已把意思说清）。
    struct Segment: Equatable {
        let id: String
        let text: String
        let isWarning: Bool
    }

    /// figures 是本会话的用量：Token 数、缓存命中，或「暂无用量记录」；还没有会话（写新会话）时为空。
    let figures: [Segment]
}

/// AgentPresentation 把模型整理成界面上的文字，纯函数，所以能不起界面就测。
enum AgentPresentation {
    /// title 是列表与对话头上的会话名；没有名字的叫「未命名会话」。
    static func title(of thread: AgentThread) -> String {
        thread.title.isEmpty ? AgentMessages.untitledThread : thread.title
    }

    /// meta 是列表项的第二行：运行中，或最后动过的时间。
    static func meta(of thread: AgentThread, timeZone: TimeZone = .current) -> String {
        thread.running ? AgentMessages.running : Format.dateTime(thread.updatedAt, timeZone: timeZone)
    }

    /// banner 是 Codex 服务有问题时的横幅：只在明确知道「没连上」时才有，一次网络抖动没读到不该吓人。
    static func banner(for status: AgentStatus?) -> AgentBanner? {
        guard let status, !status.connected else { return nil }
        return status.installed
            ? AgentBanner(heading: AgentMessages.notConnectedHeading, text: AgentMessages.notConnectedText)
            : AgentBanner(heading: AgentMessages.notInstalledHeading, text: AgentMessages.notInstalledText)
    }

    /// summary 是用量摘要。`usage` 是这个会话累计的用量，还没有会话（写新会话）或还没加载好时为 nil。
    static func summary(usage: AgentUsageTotals?) -> AgentUsageSummary {
        AgentUsageSummary(figures: figureSegments(usage))
    }

    /// turnUsage 是每一轮末尾那一行的几段文字：本轮 Token、输入（含缓存命中）、输出。
    /// 这一轮还没有数字（或发生在记账之前）时为 nil，不摆一行零。逐条对应 Web 的 `TurnView.vue`。
    static func turnUsage(_ usage: AgentUsageTotals?) -> [String]? {
        guard let usage, AgentUsageFormat.totalTokens(usage) > 0 else { return nil }
        return [
            AgentMessages.turnTokens(AgentUsageFormat.formatTokens(AgentUsageFormat.totalTokens(usage))),
            AgentMessages.turnInput(
                AgentUsageFormat.formatTokens(usage.input),
                hit: AgentUsageFormat.formatPercent(AgentUsageFormat.cacheHitRate(usage))),
            AgentMessages.turnOutput(AgentUsageFormat.formatTokens(usage.output)),
        ]
    }

    private static func figureSegments(_ usage: AgentUsageTotals?) -> [AgentUsageSummary.Segment] {
        guard let usage else { return [] }
        guard AgentUsageFormat.totalTokens(usage) > 0 else {
            return [.init(id: "none", text: AgentMessages.noUsage, isWarning: false)]
        }
        return [
            .init(
                id: "tokens",
                text: AgentMessages.usageTokens(AgentUsageFormat.formatTokens(AgentUsageFormat.totalTokens(usage))),
                isWarning: false),
            .init(
                id: "hit",
                text: AgentMessages.usageHit(AgentUsageFormat.formatPercent(AgentUsageFormat.cacheHitRate(usage))),
                isWarning: false),
        ]
    }
}
