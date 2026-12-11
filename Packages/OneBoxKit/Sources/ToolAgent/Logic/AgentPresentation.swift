import Foundation
import OneBoxCore

/// AgentBanner 是 Codex 服务有问题时页面顶上的一条横幅。
struct AgentBanner: Equatable {
    let heading: String
    let text: String
}

/// AgentUsageSummary 是输入框上方那一行（或几行）用量：DeepSeek 的会话摆 Token、缓存命中、预估金额、余额与提醒，
/// OpenRouter 的会话不记账，摆的是模型和免费模型今天的剩余次数。逐条对应 Web 的 `UsageSummary.vue`。
struct AgentUsageSummary: Equatable {
    /// Segment 是一段文字：`id` 给界面做标识，`isWarning` 说明要不要用警示色（颜色之外文字本身已把意思说清）。
    struct Segment: Equatable {
        let id: String
        let text: String
        let isWarning: Bool
    }

    let isOpenRouter: Bool
    /// identity 是 OpenRouter 的「OpenRouter · 模型」；DeepSeek 为空。
    let identity: String
    /// quota 是 OpenRouter 的剩余次数；没有数字可摆（没读到、没有 Key、OpenRouter 没报）时为 nil。
    let quota: Segment?
    /// figures 是本会话的用量：Token 数、缓存命中、预估金额，或「暂无用量记录」；还没有会话（写新会话）时为空。
    let figures: [Segment]
    /// balance 是 DeepSeek 账户余额，或读不到的原因；还没取到时为 nil。
    let balance: Segment?
    let notes: [String]
}

/// AgentPresentation 把模型整理成界面上的文字，纯函数，所以能不起界面就测。
enum AgentPresentation {
    /// title 是列表与对话头上的会话名；没有名字的叫「未命名会话」。
    static func title(of thread: AgentThread) -> String {
        thread.title.isEmpty ? AgentMessages.untitledThread : thread.title
    }

    /// meta 是列表项的第二行：运行中，或最后动过的时间；OpenRouter 的会话前面标出服务商。
    static func meta(of thread: AgentThread, timeZone: TimeZone = .current) -> String {
        let when = thread.running ? AgentMessages.running : Format.dateTime(thread.updatedAt, timeZone: timeZone)
        return thread.provider == .openrouter ? "\(AgentMessages.openRouter) · \(when)" : when
    }

    /// banner 是 Codex 服务有问题时的横幅：只在明确知道「没连上」时才有，一次网络抖动没读到不该吓人。
    static func banner(for status: AgentStatus?) -> AgentBanner? {
        guard let status, !status.connected else { return nil }
        return status.installed
            ? AgentBanner(heading: AgentMessages.notConnectedHeading, text: AgentMessages.notConnectedText)
            : AgentBanner(heading: AgentMessages.notInstalledHeading, text: AgentMessages.notInstalledText)
    }

    /// providerName 是服务商在选择器里的名字。
    static func providerName(_ provider: AgentProvider) -> String {
        provider == .openrouter ? AgentMessages.openRouter : AgentMessages.deepSeek
    }

    /// summary 是用量摘要。`usage` 是这个会话累计的用量，还没有会话（写新会话）或还没加载好时为 nil，只摆余额。
    static func summary(
        provider: AgentProvider, model: String, usage: AgentUsageTotals?, balance: AgentBalance?, quota: AgentQuota?,
        notes: [String]
    ) -> AgentUsageSummary {
        if provider == .openrouter {
            let identity = [AgentMessages.openRouter, model].filter { !$0.isEmpty }.joined(separator: " · ")
            return AgentUsageSummary(
                isOpenRouter: true, identity: identity, quota: quotaSegment(quota), figures: [], balance: nil, notes: []
            )
        }
        return AgentUsageSummary(
            isOpenRouter: false, identity: "", quota: nil, figures: figureSegments(usage),
            balance: balanceSegment(balance), notes: notes)
    }

    /// turnUsage 是每一轮末尾那一行的几段文字：本轮 Token、输入（含缓存命中）、输出、金额。
    /// 这一轮还没有数字（或发生在记账之前）时为 nil，不摆一行零。逐条对应 Web 的 `TurnView.vue`。
    static func turnUsage(_ usage: AgentUsageTotals?) -> [String]? {
        guard let usage, AgentUsageFormat.totalTokens(usage) > 0 else { return nil }
        return [
            AgentMessages.turnTokens(AgentUsageFormat.formatTokens(AgentUsageFormat.totalTokens(usage))),
            AgentMessages.turnInput(
                AgentUsageFormat.formatTokens(usage.input),
                hit: AgentUsageFormat.formatPercent(AgentUsageFormat.cacheHitRate(usage))),
            AgentMessages.turnOutput(AgentUsageFormat.formatTokens(usage.output)),
            AgentUsageFormat.formatCost(usage.cost),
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
            .init(
                id: "cost", text: AgentMessages.usageCost(AgentUsageFormat.formatCost(usage.cost)), isWarning: false),
        ]
    }

    private static func balanceSegment(_ balance: AgentBalance?) -> AgentUsageSummary.Segment? {
        guard let balance else { return nil }
        if balance.state == .ok {
            let amount = AgentMessages.balance(AgentUsageFormat.formatBalance(balance))
            return .init(
                id: "balance", text: balance.available ? amount : amount + AgentMessages.balanceShort,
                isWarning: !balance.available)
        }
        // 读不到时写原因，不写一个会错的数字；没配 Key 只是还没设置，不当警告。
        return .init(id: "balance", text: balance.message, isWarning: balance.state == .failed)
    }

    private static func quotaSegment(_ quota: AgentQuota?) -> AgentUsageSummary.Segment? {
        guard let quota else { return nil }
        switch quota.state {
        case .ok:
            let text = AgentMessages.quota(remaining: quota.remaining, limit: quota.limit)
            let usedUp = quota.remaining == 0
            return .init(id: "quota", text: usedUp ? text + AgentMessages.quotaUsedUp : text, isWarning: usedUp)
        case .failed:
            return .init(id: "quota", text: quota.message, isWarning: true)
        case .none, .noKey:
            return nil
        }
    }
}
