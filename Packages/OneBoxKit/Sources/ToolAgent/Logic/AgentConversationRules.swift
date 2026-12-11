import CoreGraphics
import Foundation

/// AgentScrollRules 是对话页「跟着最新的内容往下走」的规则，纯函数，所以能不起界面就测。逐条对应 Web 的 `ChatLog.vue`。
enum AgentScrollRules {
    /// stickDistance 是离底部不到这么远就算「贴着底部」：新内容出来时页面跟着往下走；用户往上翻了就不再打扰他。
    static let stickDistance: CGFloat = 120

    static func isStuck(distanceToBottom: CGFloat) -> Bool {
        distanceToBottom <= stickDistance
    }

    /// prependedAnchor 判断回合列表是不是在前面接上了更早的回合：原来的第一个回合现在不在第一位，就是。
    /// 返回它的 id，页面把它留在原来的位置，用户正在看的那一屏就不会被顶走；整份换了（原来的第一个回合不在新列表里）不算，
    /// 那是新内容，不是更早的消息。
    static func prependedAnchor(previous: [AgentTurn], now: [AgentTurn]) -> String? {
        guard let first = previous.first, let index = now.firstIndex(where: { $0.id == first.id }), index > 0 else {
            return nil
        }
        return first.id
    }
}

/// AgentDiffLine 是文件改动里的一行，连同它该用什么颜色。
struct AgentDiffLine: Equatable {
    enum Kind: Equatable {
        case added
        case removed
        /// hunk 是 `@@ … @@` 的位置行，以及「没有换行结尾」这类说明。
        case hunk
        /// header 是第一处改动之前的文件头（`--- a/…`、`+++ b/…`）。
        case header
        case context
    }

    let text: String
    let kind: Kind
}

/// AgentDiff 把一份文件改动的差异按行分类。iOS 独有：Web 把差异原样放进一个等宽的框，手机上加了红绿两色。
/// 颜色之外每行开头的 `+`、`-` 仍然在，所以颜色只是加强，不是唯一的信号。
enum AgentDiff {
    /// lines 只给「修改」且真有差异位置行（`@@`）的上色；新增与删除的文件，Codex 给的是文件内容而不是差异，
    /// 内容里以 `-` 或 `+` 开头的行（比如 Markdown 的列表）不能被当成删掉和加上的。
    static func lines(of edit: AgentFileEdit) -> [AgentDiffLine] {
        var rows = edit.diff.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if rows.last == "" { rows.removeLast() }
        guard edit.kind == .update, rows.contains(where: { $0.hasPrefix("@@") }) else {
            return rows.map { AgentDiffLine(text: $0, kind: .context) }
        }
        var inHunk = false
        return rows.map { row in
            if row.hasPrefix("@@") {
                inHunk = true
                return AgentDiffLine(text: row, kind: .hunk)
            }
            guard inHunk else { return AgentDiffLine(text: row, kind: .header) }
            switch row.first {
            case "+": return AgentDiffLine(text: row, kind: .added)
            case "-": return AgentDiffLine(text: row, kind: .removed)
            case "\\": return AgentDiffLine(text: row, kind: .hunk)
            default: return AgentDiffLine(text: row, kind: .context)
            }
        }
    }
}
