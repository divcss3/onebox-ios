import Foundation
import OneBoxCore

/// AgentItemFormat 把对话里的步骤写成折叠行上的文字：命令的标题与状态、文件改动的标题、思考的正文。逐条对应 Web 的 `format.ts`。
enum AgentItemFormat {
    /// stepDuration 写一步操作用了多久：「不到 1 秒」「12 秒」「2 分钟 5 秒」。
    static func stepDuration(_ ms: Double) -> String {
        ms < 1000 ? AgentMessages.underASecond : Format.duration(ms / 1000)
    }

    /// commandTitle 是命令折叠行上的标题：去掉 shell 的包装，取第一行有内容的文字，多行的在后面加省略号。
    /// 原样当标题满眼都是包装，看不出在做什么。
    ///
    /// 包装指 Codex 包在 shell 命令外面的 `/bin/bash -lc '…'`；引号里再有同种引号（转义过的）就认不准，那时宁可原样显示。
    /// 正则写在函数里：`Regex` 不是 `Sendable`，放成静态常量过不了严格并发检查。
    static func commandTitle(_ command: String) -> String {
        let shellWrapper = #/^(?:/\S*/)?(?:ba|z)?sh\s+-\w*c\s+(?:"(?<double>[^"]*)"|'(?<single>[^']*)')$/#
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: String
        if let wrapped = trimmed.wholeMatch(of: shellWrapper) {
            body = String(wrapped.double ?? wrapped.single ?? Substring(command))
        } else {
            body = command
        }
        let lines = body.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return AgentMessages.commandFallbackTitle }
        let squeezed = first.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return "$ \(squeezed)" + (lines.count > 1 ? " …" : "")
    }

    /// commandMeta 是命令折叠行右侧的状态：在跑、被拒绝、被停止、退出码不是 0、失败，或者用了多久。
    static func commandMeta(_ item: AgentCommand) -> String {
        switch item.status {
        case .inProgress:
            return AgentMessages.running
        case .declined, .interrupted:
            return stepLabel(item.status)
        case .completed, .failed:
            break
        }
        if let code = item.exitCode, code != 0 { return AgentMessages.exitCode(describe(code)) }
        if item.status == .failed { return stepLabel(.failed) }
        guard let ms = item.durationMs else { return stepLabel(.completed) }
        return stepDuration(ms)
    }

    /// stepMeta 是命令以外的步骤右侧的状态：做完了的不需要再标一遍，其余状态才值得提醒，空串表示不显示。
    static func stepMeta(_ status: AgentStepStatus) -> String {
        status == .completed ? "" : stepLabel(status)
    }

    private static func stepLabel(_ status: AgentStepStatus) -> String {
        switch status {
        case .inProgress: AgentMessages.stepInProgress
        case .completed: AgentMessages.stepCompleted
        case .failed: AgentMessages.stepFailed
        case .declined: AgentMessages.stepDeclined
        case .interrupted: AgentMessages.stepInterrupted
        }
    }

    /// describe 把退出码写成整数；服务器给了小数或大得放不进整数的数，就原样写出来，不能崩。
    private static func describe(_ code: Double) -> String {
        Int(exactly: code).map(String.init) ?? String(code)
    }

    /// fileName 是路径的最后一段；Windows 风格的反斜杠也认，一段都没有就用整段文字。
    static func fileName(_ path: String) -> String {
        path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? path
    }

    static func changeVerb(_ change: AgentFileEdit) -> String {
        switch change.kind {
        case .add: AgentMessages.changeAdd
        case .delete: AgentMessages.changeDelete
        case .update: change.movePath == nil ? AgentMessages.changeUpdate : AgentMessages.changeRename
        }
    }

    /// fileChangeTitle 是文件修改折叠行的标题：只动一个文件就说是哪个，多个就说几个。
    static func fileChangeTitle(_ item: AgentFileChange) -> String {
        if item.changes.count == 1, let only = item.changes.first {
            return "\(changeVerb(only)) \(fileName(only.path))"
        }
        return item.changes.isEmpty ? AgentMessages.changeFiles : AgentMessages.changedFiles(item.changes.count)
    }

    /// reasoningText 是思考的文字：模型给了摘要就用摘要，没有（或全是空的）就用原文；段与段之间空一行，让 Markdown 分段。
    static func reasoningText(_ item: AgentReasoning) -> String {
        let summary = nonBlank(item.summary)
        return (summary.isEmpty ? nonBlank(item.content) : summary).joined(separator: "\n\n")
    }

    private static func nonBlank(_ parts: [String]) -> [String] {
        parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
