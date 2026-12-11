import Foundation
import Testing

@testable import ToolRewards

/// 运行记录、最近的错误与日志行的写法，口径对应 Web 的 `HistoryList.vue`、`RewardsView.vue`、`LogPanel.vue`。
struct RewardsHistoryTests {
    private let utc = TimeZone(identifier: "UTC")!

    private func account(
        status: String = "completed", error: String = "", incomplete: Int? = nil, collected: Int? = 35,
        email: String = "alice@example.test"
    ) -> HistoryAccount {
        HistoryAccount(
            email: email, status: status, balance: nil, collected: collected, error: error, incomplete: incomplete)
    }

    private func entry(
        level: String = "info", user: String = "alice@example.test", platform: String = "desktop",
        title: String = "login", message: String = "Signed in", ts: String = "2026-12-08T01:02:03Z"
    ) -> LogEntry {
        LogEntry(id: 1, ts: ts, level: level, user: user, platform: platform, title: title, message: message)
    }

    // MARK: 一个账号的备注

    @Test("真正失败：红色，原话照搬")
    func failureIsRedWithTheScriptsWords() {
        #expect(
            RewardsHistory.note(for: account(status: "failed", error: "Login failed: fixture"))
                == HistoryNote(text: "Login failed: fixture", tone: .danger))
        #expect(
            RewardsHistory.note(for: account(status: "interrupted", error: "Run was interrupted"))
                == HistoryNote(text: "Run was interrupted", tone: .danger))
    }

    @Test("部分完成而且知道数目：琥珀色，说人话")
    func partialWithACountIsAmber() {
        #expect(
            RewardsHistory.note(for: account(status: "partial", error: "Some tasks failed", incomplete: 2))
                == HistoryNote(text: "有 2 项任务没做完或没能确认", tone: .warning))
    }

    @Test("部分完成但不知道数目：脚本的英文原样放着，低调，并写明是英文")
    func partialWithoutACountIsQuiet() {
        #expect(
            RewardsHistory.note(for: account(status: "partial", error: "Some tasks failed", incomplete: nil))
                == HistoryNote(text: "脚本的说明（英文）：Some tasks failed", tone: .muted))
        #expect(
            RewardsHistory.note(for: account(status: "partial", error: "Some tasks failed", incomplete: 0))
                == HistoryNote(text: "脚本的说明（英文）：Some tasks failed", tone: .muted),
            "数目是 0 也不说「有 0 项」")
    }

    @Test("失败但没有原话：有没做完的数目就说数目，什么都没有就没有备注")
    func failureWithoutWords() {
        #expect(
            RewardsHistory.note(for: account(status: "failed", error: "", incomplete: 3))
                == HistoryNote(text: "有 3 项任务没做完或没能确认", tone: .warning))
        #expect(RewardsHistory.note(for: account(status: "failed", error: "", incomplete: nil)) == nil)
    }

    @Test("已完成：不写英文说明；但还有没做完的任务照样提醒")
    func completedStaysQuiet() {
        #expect(RewardsHistory.note(for: account(status: "completed", error: "stale note")) == nil)
        #expect(RewardsHistory.note(for: account(status: "completed", error: "")) == nil)
        #expect(
            RewardsHistory.note(for: account(status: "completed", error: "", incomplete: 1))
                == HistoryNote(text: "有 1 项任务没做完或没能确认", tone: .warning))
    }

    @Test("状态词前后有空白、大小写不同也认得")
    func statusIsNormalised() {
        #expect(RewardsHistory.note(for: account(status: " Completed ", error: "stale note")) == nil)
        #expect(
            RewardsHistory.note(for: account(status: "FAILED", error: "x"))
                == HistoryNote(text: "x", tone: .danger))
    }

    @Test("已跳过、已取消这类中性状态带着英文说明：低调写出来")
    func neutralStatusWithAnErrorIsQuiet() {
        #expect(
            RewardsHistory.note(for: account(status: "skipped", error: "No password saved"))
                == HistoryNote(text: "脚本的说明（英文）：No password saved", tone: .muted))
    }

    // MARK: 一轮运行

    private func run(
        id: String = "r1", status: String = "completed", started: String = "2026-12-07T09:00:00Z",
        ended: String = "2026-12-07T09:12:30Z", collected: Int? = 70, accounts: [HistoryAccount]? = nil
    ) -> HistoryRun {
        HistoryRun(
            runID: id, operation: "run", status: status, startedAt: started, endedAt: ended, collected: collected,
            accounts: accounts ?? [account()])
    }

    @Test("一轮：开始时间精确到分，共获得多少分，用时多久")
    func runRowSummary() throws {
        let row = try #require(RewardsHistory.rows([run()], timeZone: utc).first)
        #expect(row.id == "r1")
        #expect(row.started == "2026-12-07 09:00")
        #expect(row.status == "completed")
        #expect(row.summary == "共获得 +70 分 · 用时 12 分钟 30 秒")
    }

    @Test("时间按读者所在的时区写")
    func startIsInTheReadersTimeZone() throws {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let row = try #require(RewardsHistory.rows([run()], timeZone: shanghai).first)
        #expect(row.started == "2026-12-07 17:00")
    }

    @Test("没结束的一轮没有用时，不写「用时」两个字")
    func unfinishedRunHasNoElapsed() throws {
        let row = try #require(
            RewardsHistory.rows([run(status: "running", ended: "", collected: 10)], timeZone: utc).first)
        #expect(row.summary == "共获得 +10 分")
    }

    @Test("结束时间早于开始（时钟不准）也不写用时")
    func backwardsClockHasNoElapsed() throws {
        let row = try #require(
            RewardsHistory.rows([run(started: "2026-12-07T09:10:00Z", ended: "2026-12-07T09:00:00Z")], timeZone: utc)
                .first)
        #expect(row.summary == "共获得 +70 分")
    }

    @Test("不知道得了多少分写破折号，不写成 0")
    func unknownGainIsADash() throws {
        let row = try #require(RewardsHistory.rows([run(collected: nil)], timeZone: utc).first)
        #expect(row.summary.hasPrefix("共获得 — 分"))
    }

    @Test("0 分就写 0")
    func zeroGainIsZero() throws {
        let row = try #require(RewardsHistory.rows([run(collected: 0)], timeZone: utc).first)
        #expect(row.summary.hasPrefix("共获得 0 分"))
    }

    @Test("每个账号一行：邮箱、得分、状态与备注；顺序照服务器给的")
    func accountRows() throws {
        let accounts = [
            account(status: "partial", error: "x", incomplete: 2, collected: 35, email: "a@example.test"),
            account(status: "failed", error: "Login failed", collected: nil, email: "b@example.test"),
            account(status: "completed", collected: 0, email: "c@example.test"),
        ]
        let row = try #require(RewardsHistory.rows([run(accounts: accounts)], timeZone: utc).first)
        #expect(row.accounts.map(\.email) == ["a@example.test", "b@example.test", "c@example.test"])
        #expect(row.accounts.map(\.gain) == ["+35 分", "— 分", "0 分"])
        #expect(row.accounts.map(\.status) == ["partial", "failed", "completed"])
        #expect(row.accounts.map { $0.note?.tone } == [.warning, .danger, nil])
    }

    @Test("同一轮里邮箱重复也不会撞键：账号行用序号区分")
    func duplicateEmailsGetDistinctIDs() throws {
        let accounts = [account(email: "same@example.test"), account(email: "same@example.test")]
        let row = try #require(RewardsHistory.rows([run(accounts: accounts)], timeZone: utc).first)
        #expect(Set(row.accounts.map(\.id)).count == 2)
    }

    @Test("多轮的顺序照服务器给的，不重排")
    func runOrderIsKept() {
        let rows = RewardsHistory.rows([run(id: "new"), run(id: "old")], timeZone: utc)
        #expect(rows.map(\.id) == ["new", "old"])
    }

    @Test("没有记录就是空数组")
    func noRuns() {
        #expect(RewardsHistory.rows([], timeZone: utc).isEmpty)
    }

    // MARK: 最近的错误与日志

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
        #expect(RewardsMessages.historyTitle == "运行记录（最近 24 小时）")
        #expect(RewardsMessages.noHistory == "最近 24 小时没有运行记录。到了定时的时间，或者点「立即运行」之后，这里会出现每一轮的结果。")
        #expect(RewardsMessages.logsTitle == "日志")
        #expect(RewardsMessages.logsIntro == "脚本的运行日志，排查登录失败、任务中断时看。")
        #expect(RewardsMessages.openLogs == "查看最近的日志")
        #expect(RewardsMessages.logsNote == "最近 200 条，最新的在最上面。")
        #expect(RewardsMessages.refresh == "刷新")
        #expect(RewardsMessages.logsLoadFailureTitle == "无法加载日志")
        #expect(RewardsMessages.noLogs == "还没有日志。")
    }
}
