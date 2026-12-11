import Foundation
import OneBoxCore

/// RunLook 是一次备份结果在页面上的长相：一个词加一种语气（语气决定颜色，词本身也说明结果，颜色不是唯一的信号）。
public struct RunLook: Sendable, Equatable {
    public enum Tone: Sendable, Equatable { case success, warning, danger, muted }

    public let label: String
    public let tone: Tone
}

/// BackupFormat 是备份页上一行行文字的写法，口径逐条对应 Web 的 `format.ts` 与 `status.ts`。
public enum BackupFormat {
    /// 未知的状态词最多显示这么多个字，免得一个新状态把整行撑坏。
    private static let maxRawLength = 24

    /// summarizeRun 把一次备份写成一行摘要：「数据库 1.2 MB · 上传 3 个文件（4.5 MB） · 120 个没变化，已跳过 · 用时 12 秒」。
    public static func summarizeRun(_ run: RunRecord) -> String {
        var parts: [String] = []
        if let name = run.dbName, !name.isEmpty {
            parts.append("数据库 \(Format.bytes(Double(run.dbBytes ?? 0)))")
        } else {
            parts.append("数据库没有备份")
        }

        if run.filesUploaded + run.filesSkipped + run.filesFailed == 0 {
            parts.append("没有文件")
        } else {
            parts.append(
                run.filesBytes > 0
                    ? "上传 \(run.filesUploaded) 个文件（\(Format.bytes(Double(run.filesBytes)))）"
                    : "上传 \(run.filesUploaded) 个文件")
            if run.filesSkipped > 0 { parts.append("\(run.filesSkipped) 个没变化，已跳过") }
            if run.filesFailed > 0 { parts.append("\(run.filesFailed) 个失败") }
        }

        if run.pruned > 0 { parts.append("清理了 \(run.pruned) 份旧数据库备份") }
        if let seconds = elapsedSeconds(run) { parts.append("用时 \(Format.duration(seconds))") }
        return parts.joined(separator: " · ")
    }

    /// elapsedSeconds 是这次备份花的秒数；没有结束时间、时间读不懂、结束早于开始都当作没有。
    private static func elapsedSeconds(_ run: RunRecord) -> Double? {
        guard
            let end = run.finishedAt,
            let started = DateParsing.iso8601(run.startedAt),
            let finished = DateParsing.iso8601(end),
            finished >= started
        else { return nil }
        return finished.timeIntervalSince(started)
    }

    /// safeHTTPSURL 只在地址确是 https 时才交回它：授权页的网址来自 Google 的响应，不该让页面去点一个 `javascript:` 之类的地址。
    public static func safeHTTPSURL(_ raw: String?) -> URL? {
        guard
            let raw,
            let components = URLComponents(string: raw),
            components.scheme?.lowercased() == "https",
            let host = components.host, !host.isEmpty
        else { return nil }
        return components.url
    }

    /// describeRun 把状态词翻成页面上的字与语气；不认识的原样显示（截断过长的），别让一个新状态把整行弄空。
    public static func describeRun(_ status: String) -> RunLook {
        let key = status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch key {
        case "": return RunLook(label: "未知", tone: .muted)
        case "ok": return RunLook(label: "成功", tone: .success)
        case "partial": return RunLook(label: "部分成功", tone: .warning)
        case "failed": return RunLook(label: "失败", tone: .danger)
        default: return RunLook(label: String(key.prefix(maxRawLength)), tone: .muted)
        }
    }
}
