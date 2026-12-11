import Foundation
import Testing

@testable import ToolAgent

/// 逐条对应 Web 的 `format.test.ts`：折叠行上的标题、状态与时长怎么写。
struct AgentItemFormatTests {
    private func command(
        _ text: String = "ls", status: AgentStepStatus = .completed, exitCode: Double? = 0, durationMs: Double? = 300
    ) -> AgentCommand {
        AgentCommand(
            id: "c", command: text, cwd: "/srv", status: status, output: "", truncated: false, exitCode: exitCode,
            durationMs: durationMs)
    }

    private func edit(
        _ path: String = "/srv/app/main.go", kind: AgentFileEdit.Kind = .update, movePath: String? = nil
    ) -> AgentFileEdit {
        AgentFileEdit(path: path, kind: kind, movePath: movePath, diff: "")
    }

    private func fileChange(_ changes: [AgentFileEdit]) -> AgentFileChange {
        AgentFileChange(id: "f", status: .completed, changes: changes)
    }

    // MARK: 时长

    @Test("不到一秒就说「不到 1 秒」，不写 0 秒")
    func underASecond() {
        #expect(AgentItemFormat.stepDuration(0) == "不到 1 秒")
        #expect(AgentItemFormat.stepDuration(999) == "不到 1 秒")
    }

    @Test("数整秒，再数分钟")
    func wholeSeconds() {
        #expect(AgentItemFormat.stepDuration(1000) == "1 秒")
        #expect(AgentItemFormat.stepDuration(12_400) == "12 秒")
        #expect(AgentItemFormat.stepDuration(125_000) == "2 分钟 5 秒")
    }

    // MARK: 命令的标题

    @Test("命令前面加一个提示符")
    func promptPrefix() {
        #expect(AgentItemFormat.commandTitle("ls -la /srv") == "$ ls -la /srv")
    }

    @Test("去掉 Codex 包在 shell 命令外面的 `bash -lc`")
    func dropsTheShellWrapper() {
        #expect(AgentItemFormat.commandTitle("/bin/bash -lc \"ls -la\"") == "$ ls -la")
        #expect(AgentItemFormat.commandTitle("bash -c 'df -h'") == "$ df -h")
        #expect(AgentItemFormat.commandTitle("/usr/bin/zsh -lc \"echo 'hi'\"") == "$ echo 'hi'")
        #expect(AgentItemFormat.commandTitle("sh -c \"uptime\"") == "$ uptime")
    }

    @Test("引号里再有引号就认不准，宁可原样显示")
    func keepsTheWrapperWhenAmbiguous() {
        #expect(AgentItemFormat.commandTitle("bash -lc \"echo \\\"x\\\"\"") == "$ bash -lc \"echo \\\"x\\\"\"")
        #expect(AgentItemFormat.commandTitle("bash -lc \"a\" && \"b\"") == "$ bash -lc \"a\" && \"b\"")
    }

    @Test("取第一行有内容的文字，还有后续就加省略号")
    func firstLineWithAnEllipsis() {
        #expect(AgentItemFormat.commandTitle("\n  cd /srv  \nls\n") == "$ cd /srv …")
        #expect(AgentItemFormat.commandTitle("/bin/bash -lc \"cd /srv\nls\"") == "$ cd /srv …")
        #expect(AgentItemFormat.commandTitle("\r\ncd /srv\r\nls\r\n") == "$ cd /srv …")
    }

    @Test("连着的空白压成一个空格")
    func squeezesWhitespace() {
        #expect(AgentItemFormat.commandTitle("grep   -rn\t\"x\"    .") == "$ grep -rn \"x\" .")
    }

    @Test("还没有文字的命令有个名字")
    func aCommandWithoutText() {
        #expect(AgentItemFormat.commandTitle("") == "命令")
        #expect(AgentItemFormat.commandTitle("  \n ") == "命令")
        #expect(AgentItemFormat.commandTitle("bash -lc \"\"") == "命令")
    }

    // MARK: 命令的状态

    @Test("在跑的时候写「运行中」")
    func running() {
        #expect(AgentItemFormat.commandMeta(command(status: .inProgress, exitCode: nil, durationMs: nil)) == "运行中")
    }

    @Test("被拒绝、被停止各说各的")
    func declinedAndStopped() {
        #expect(AgentItemFormat.commandMeta(command(status: .declined, exitCode: nil)) == "已拒绝")
        #expect(AgentItemFormat.commandMeta(command(status: .interrupted, exitCode: nil, durationMs: nil)) == "已停止")
    }

    @Test("退出码不是 0 就写出来，哪怕步骤标的是已完成")
    func exitCode() {
        #expect(AgentItemFormat.commandMeta(command(exitCode: 2)) == "退出码 2")
        #expect(AgentItemFormat.commandMeta(command(status: .failed, exitCode: 127)) == "退出码 127")
        #expect(AgentItemFormat.commandMeta(command(exitCode: -1)) == "退出码 -1")
    }

    @Test("失败而没有退出码就写「失败」")
    func failedWithoutAnExitCode() {
        #expect(AgentItemFormat.commandMeta(command(status: .failed, exitCode: nil)) == "失败")
    }

    @Test("成功的命令写用了多久；不知道多久就写「已完成」")
    func duration() {
        #expect(AgentItemFormat.commandMeta(command(durationMs: 4200)) == "4 秒")
        #expect(AgentItemFormat.commandMeta(command(durationMs: 40)) == "不到 1 秒")
        #expect(AgentItemFormat.commandMeta(command(durationMs: nil)) == "已完成")
    }

    @Test("退出码不是整数也不会崩，原样写出来")
    func aStrangeExitCode() {
        #expect(AgentItemFormat.commandMeta(command(exitCode: 1.5)) == "退出码 1.5")
        #expect(AgentItemFormat.commandMeta(command(exitCode: 1e30)).hasPrefix("退出码 "))
    }

    // MARK: 步骤的状态

    @Test("顺利做完的步骤不再标一遍")
    func quietWhenCompleted() {
        #expect(AgentItemFormat.stepMeta(.completed) == "")
    }

    @Test("其余状态都有名字")
    func everyOtherStatus() {
        #expect(AgentItemFormat.stepMeta(.inProgress) == "进行中")
        #expect(AgentItemFormat.stepMeta(.failed) == "失败")
        #expect(AgentItemFormat.stepMeta(.declined) == "已拒绝")
        #expect(AgentItemFormat.stepMeta(.interrupted) == "已停止")
    }

    // MARK: 文件修改

    @Test("路径的最后一段，反斜杠也认")
    func fileName() {
        #expect(AgentItemFormat.fileName("/srv/app/main.go") == "main.go")
        #expect(AgentItemFormat.fileName("C:\\code\\main.go") == "main.go")
        #expect(AgentItemFormat.fileName("main.go") == "main.go")
    }

    @Test("末尾的斜杠不算；一段都没有就用整段文字")
    func fileNameEdgeCases() {
        #expect(AgentItemFormat.fileName("/srv/app/") == "app")
        #expect(AgentItemFormat.fileName("/") == "/")
        #expect(AgentItemFormat.fileName("") == "")
    }

    @Test("三种改动分得清，带了新路径的修改是重命名")
    func changeVerbs() {
        #expect(AgentItemFormat.changeVerb(edit(kind: .add)) == "新增")
        #expect(AgentItemFormat.changeVerb(edit(kind: .delete)) == "删除")
        #expect(AgentItemFormat.changeVerb(edit(kind: .update)) == "修改")
        #expect(AgentItemFormat.changeVerb(edit(kind: .update, movePath: "/srv/app/new.go")) == "重命名")
    }

    @Test("只动一个文件就说是哪个")
    func titleOfOneFile() {
        #expect(
            AgentItemFormat.fileChangeTitle(fileChange([edit("/srv/notes.md", kind: .add)])) == "新增 notes.md")
    }

    @Test("动了好几个就说几个")
    func titleOfSeveralFiles() {
        let item = fileChange([edit(), edit("/srv/b.go"), edit("/srv/c.go")])
        #expect(AgentItemFormat.fileChangeTitle(item) == "修改了 3 个文件")
    }

    @Test("还不知道是哪些文件时有个名字")
    func titleBeforeTheFilesAreKnown() {
        #expect(AgentItemFormat.fileChangeTitle(fileChange([])) == "修改文件")
    }

    // MARK: 思考

    private func reasoning(_ summary: [String], _ content: [String]) -> AgentReasoning {
        AgentReasoning(id: "r", summary: summary, content: content)
    }

    @Test("有摘要就用摘要，每段之间空一行")
    func prefersTheSummary() {
        #expect(AgentItemFormat.reasoningText(reasoning(["先看磁盘", "再看内存"], ["原文"])) == "先看磁盘\n\n再看内存")
    }

    @Test("没有摘要（或全是空白）就用原文")
    func fallsBackToTheRawText() {
        #expect(AgentItemFormat.reasoningText(reasoning([], ["想了一下", "又想了一下"])) == "想了一下\n\n又想了一下")
        #expect(AgentItemFormat.reasoningText(reasoning(["  ", ""], ["原文"])) == "原文")
    }

    @Test("什么都没写就是空的，没有可折叠的东西")
    func emptyWhenNothingWasSaid() {
        #expect(AgentItemFormat.reasoningText(reasoning(["  "], ["\n"])) == "")
        #expect(AgentItemFormat.reasoningText(reasoning([], [])) == "")
    }

    @Test("每段两端的空白去掉")
    func trimsEachPart() {
        #expect(AgentItemFormat.reasoningText(reasoning(["  先看  \n"], [])) == "先看")
    }
}
