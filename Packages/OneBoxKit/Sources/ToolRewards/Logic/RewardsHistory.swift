import Foundation
import OneBoxCore

/// HistoryNote 是一个账号在某一轮里的备注：说明这一轮它为什么不算顺利。
public struct HistoryNote: Sendable, Equatable {
    public let text: String
    /// tone 只有三种：失败的红色、没做完的琥珀色、脚本说明的低调色（`.muted`）。
    public let tone: RewardsTone
}

/// HistoryAccountRow 是运行记录里一个账号的一行。
public struct HistoryAccountRow: Sendable, Equatable, Identifiable {
    /// id 是它在这一轮里的序号：同一轮里邮箱可以重复，不能拿邮箱当键。
    public let id: Int
    public let email: String
    /// gain 写成「+35 分」；不知道是「— 分」。
    public let gain: String
    /// status 是脚本给的原始结果词，交给状态徽标去翻译。
    public let status: String
    public let note: HistoryNote?
}

/// HistoryRunRow 是运行记录里的一轮。
public struct HistoryRunRow: Sendable, Equatable, Identifiable {
    public let id: String
    public let started: String
    public let status: String
    /// summary 是「共获得 +35 分 · 用时 21 分钟」，没结束的一轮没有用时。
    public let summary: String
    public let accounts: [HistoryAccountRow]
}

/// RewardsHistory 是运行记录、最近的错误与日志行的写法，口径逐条对应 Web 的 `HistoryList.vue`、`RewardsView.vue`、`LogPanel.vue`。
public enum RewardsHistory {
    /// rows 把服务器给的运行记录摆成页面上的行；顺序照服务器给的（新的在前），不重排。
    public static func rows(_ runs: [HistoryRun], timeZone: TimeZone = .current) -> [HistoryRunRow] {
        runs.map { run in
            HistoryRunRow(
                id: run.runID,
                started: Format.dateTime(run.startedAt, timeZone: timeZone),
                status: run.status,
                summary: RewardsMessages.historySummary(
                    gain: RewardsFormat.gain(run.collected),
                    elapsed: RewardsFormat.elapsed(from: run.startedAt, to: run.endedAt)),
                accounts: run.accounts.enumerated().map { offset, account in
                    HistoryAccountRow(
                        id: offset, email: account.email,
                        gain: RewardsMessages.historyAccountGain(RewardsFormat.gain(account.collected)),
                        status: account.status, note: note(for: account))
                })
        }
    }

    /// note 只有真正的失败才用红色；「部分完成」时脚本给的那串英文错误只是没做完的任务清单，
    /// 有任务数就改说人话，没有就低调地原样放着。
    public static func note(for account: HistoryAccount) -> HistoryNote? {
        if RewardsStatus.describe(account.status).tone == .danger, !account.error.isEmpty {
            return HistoryNote(text: account.error, tone: .danger)
        }
        if let incomplete = account.incomplete, incomplete > 0 {
            return HistoryNote(text: RewardsMessages.incompleteNote(incomplete), tone: .warning)
        }
        let status = account.status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !account.error.isEmpty, status != "completed" {
            return HistoryNote(text: RewardsMessages.quietErrorPrefix + account.error, tone: .muted)
        }
        return nil
    }

    /// tag 是一条日志的名字：优先写标题，其次平台，最后是账号；空串（不是空白）才算没有。
    public static func tag(of entry: LogEntry) -> String {
        if !entry.title.isEmpty { return entry.title }
        if !entry.platform.isEmpty { return entry.platform }
        return entry.user
    }

    /// errorHeader 是「最近的错误」里一条的标题行：时间 · 名字。
    public static func errorHeader(_ entry: LogEntry, timeZone: TimeZone = .current) -> String {
        "\(Format.dateTime(entry.ts, timeZone: timeZone)) · \(tag(of: entry))"
    }

    /// logLine 是日志页里的一行：时间 [名字] 内容。
    public static func logLine(_ entry: LogEntry, timeZone: TimeZone = .current) -> String {
        "\(Format.dateTime(entry.ts, timeZone: timeZone)) [\(tag(of: entry))] \(entry.message)"
    }

    /// logTone 决定日志一行的颜色：错误红、警告琥珀，其余是次要色。
    public static func logTone(_ level: String) -> RewardsTone {
        switch level {
        case "error": .danger
        case "warn": .warning
        default: .muted
        }
    }

    /// levelWord 是旁白里补的级别词；平常的级别不补。
    public static func levelWord(_ level: String) -> String? {
        switch level {
        case "error": RewardsMessages.levelError
        case "warn": RewardsMessages.levelWarn
        default: nil
        }
    }
}
