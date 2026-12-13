import Foundation
import Testing

@testable import ToolRewards

/// 最近的错误与日志行的写法，口径对应 Web 的 `RewardsView.vue` 与 `LogPanel.vue`。
struct RewardsHistoryTests {
    private let utc = TimeZone(identifier: "UTC")!

    private func entry(
        level: String = "info", user: String = "alice@example.test", platform: String = "desktop",
        title: String = "login", message: String = "Signed in", ts: String = "2026-12-08T01:02:03Z"
    ) -> LogEntry {
        LogEntry(id: 1, ts: ts, level: level, user: user, platform: platform, title: title, message: message)
    }

    @Test("名字依次取标题、平台、账号，空串跳过")
    func tagFallsBackFromTitleToPlatformToUser() {
        #expect(RewardsHistory.tag(of: entry(user: "u", platform: "p", title: "t")) == "t")
        #expect(RewardsHistory.tag(of: entry(user: "u", platform: "p", title: "")) == "p")
        #expect(RewardsHistory.tag(of: entry(user: "u", platform: "", title: "")) == "u")
        #expect(RewardsHistory.tag(of: entry(user: "", platform: "", title: "")).isEmpty)
    }

    @Test("错误的标题行：时间 · 名字")
    func errorHeader() {
        #expect(
            RewardsHistory.errorHeader(entry(title: "login"), timeZone: utc) == "2026-12-08 01:02 · login")
        #expect(
            RewardsHistory.errorHeader(entry(user: "bob@example.test", platform: "", title: ""), timeZone: utc)
                == "2026-12-08 01:02 · bob@example.test")
    }

    @Test("读不懂的时间原样放着，不写成 NaN")
    func unreadableTimeIsKept() {
        #expect(RewardsHistory.errorHeader(entry(ts: "yesterday"), timeZone: utc) == "yesterday · login")
    }

    @Test("日志一行：时间 [名字] 内容")
    func logLine() {
        #expect(
            RewardsHistory.logLine(entry(message: "Signed in as alice"), timeZone: utc)
                == "2026-12-08 01:02 [login] Signed in as alice")
        #expect(
            RewardsHistory.logLine(entry(user: "", platform: "", title: "", message: "x"), timeZone: utc)
                == "2026-12-08 01:02 [] x")
    }

    @Test("日志的颜色：error 红、warn 琥珀，其余是次要色")
    func logTones() {
        #expect(RewardsHistory.logTone("error") == .danger)
        #expect(RewardsHistory.logTone("warn") == .warning)
        #expect(RewardsHistory.logTone("info") == .muted)
        #expect(RewardsHistory.logTone("debug") == .muted)
        #expect(RewardsHistory.logTone("something-new") == .muted)
    }

    @Test("旁白里补一个级别词：颜色之外还有字说明这一行是错误或警告")
    func levelWordForVoiceOver() {
        #expect(RewardsHistory.levelWord("error") == "错误")
        #expect(RewardsHistory.levelWord("warn") == "警告")
        #expect(RewardsHistory.levelWord("info") == nil)
        #expect(RewardsHistory.levelWord("debug") == nil)
    }

    @Test("折叠行上的标题带着错误条数")
    func errorsTitle() {
        #expect(RewardsMessages.errorsTitle(3) == "最近的错误（3）")
    }

    @Test("几句固定的话与 Web 一字不差")
    func fixedWords() {
        #expect(RewardsMessages.logsTitle == "日志")
        #expect(RewardsMessages.logsIntro == "脚本的运行日志，排查登录失败、任务中断时看。")
        #expect(RewardsMessages.openLogs == "查看最近的日志")
        #expect(RewardsMessages.logsNote == "最近 200 条，最新的在最上面。")
        #expect(RewardsMessages.refresh == "刷新")
        #expect(RewardsMessages.logsLoadFailureTitle == "无法加载日志")
        #expect(RewardsMessages.noLogs == "还没有日志。")
    }
}
