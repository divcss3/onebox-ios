import Foundation
import OneBoxCore

/// BackupHeadline 是状态卡的标题：一句话加一个色点（色点是辅助，字本身就说明了状态）。
public struct BackupHeadline: Sendable, Equatable {
    public let text: String
    public let tone: RunLook.Tone
}

/// 状态卡上由 `BackupStatus` 推出来的几样东西，口径对应 Web 的 `StatusCard.vue`。
extension BackupStatus {
    /// headline 按「正在备份 → 授权失效 → 没配完 → 上一次的结果」的顺序挑一句。
    public var headline: BackupHeadline {
        if running { return BackupHeadline(text: BackupMessages.headlineRunning, tone: .success) }
        if setup.authInvalid { return BackupHeadline(text: BackupMessages.headlineAuthInvalid, tone: .danger) }
        if !ready { return BackupHeadline(text: BackupMessages.headlineNotReady, tone: .muted) }
        switch history.first?.status {
        case "failed": return BackupHeadline(text: BackupMessages.headlineLastFailed, tone: .danger)
        case "partial": return BackupHeadline(text: BackupMessages.headlineLastPartial, tone: .warning)
        case "ok": return BackupHeadline(text: BackupMessages.headlineHealthy, tone: .success)
        default: return BackupHeadline(text: BackupMessages.headlineReady, tone: .success)
        }
    }

    /// detail 是状态卡的第二行；时间按读者所在时区写。
    public func detail(timeZone: TimeZone = .current) -> String {
        let next = running ? nil : nextRunAt.map { Format.dateTime($0, timeZone: timeZone) }
        return BackupMessages.detailLine(intervalHours: intervalHours, keepCount: keepCount, nextRun: next)
    }

    /// lastGood 是最近一次成功的备份（历史新的在前，所以取第一个）。
    public var lastGood: RunRecord? { history.first { $0.status == "ok" } }

    /// canDisconnect：连着、或令牌已失效（要能放手），才有「断开连接」。
    public var canDisconnect: Bool { setup.authorized || setup.authInvalid }

    /// needsFastPolling 说明现在要刷得勤一些：备份在跑、或在等管理员去 Google 输入授权码。
    public var needsFastPolling: Bool { running || authorization?.isPending == true }
}
