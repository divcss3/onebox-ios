import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 夹具 JSON 的形状抄自后端的 `overview.go`；这里证明每个字段都落到对应的属性上，而不是被默默丢掉。
struct RewardsDecodingTests {
    private struct OverviewEnvelope: Decodable { let data: Overview }

    private func decode(_ name: String) throws -> Overview {
        try Fixture.decode(OverviewEnvelope.self, from: "rewards/\(name)").data
    }

    @Test("默认夹具：服务空闲、版本已是最新、定时开着，两个账号、两轮运行记录")
    func decodeDefault() throws {
        let overview = try decode("overview-default.json")
        #expect(overview.installed)
        #expect(overview.service.reachable)
        #expect(overview.service.version == "3.1.2")
        #expect(overview.service.state == .idle)
        #expect(overview.service.uptimeSec == 93784)
        #expect(!overview.service.shuttingDown)
        #expect(overview.service.error.isEmpty)
        #expect(overview.release.latest == "3.1.2")
        #expect(overview.release.url == githubReleases + "v3.1.2")
        #expect(overview.release.checkedAt == "2026-12-08T00:00:03Z")
        #expect(overview.release.updateAvailable == false)
        #expect(!overview.pendingApply)
        #expect(
            overview.schedule
                == Schedule(
                    enabled: true, startHour: 8, endHour: 12, nextAt: "2026-12-08T10:23:00+08:00", legacyCron: ""))
        #expect(overview.run == nil)
        #expect(overview.accounts.map(\.email) == ["alice@example.test", "bob@example.test"])
        #expect(overview.history.map(\.runID) == ["fixture-run-2", "fixture-run-1"])
        #expect(overview.errors.isEmpty)
        #expect(overview.degraded.isEmpty)
    }

    @Test("有统计的账号：设置、代理、积分、任务明细与打卡卡片都读到了")
    func decodeAccountWithStats() throws {
        let alice = try #require(try decode("overview-default.json").accounts.first)
        #expect(alice.index == 1)
        #expect(alice.id == 1)
        #expect(alice.hasPassword)
        #expect(alice.hasTotp)
        #expect(alice.recoveryEmail.isEmpty)
        #expect(alice.geoLocale == "auto")
        #expect(alice.langCode == "en")
        #expect(
            alice.proxy
                == AccountProxy(
                    url: "http://127.0.0.1", port: 8080, username: "fixture-user", hasPassword: true, http: true)
        )
        #expect(alice.saveFingerprintDesktop)
        #expect(!alice.saveFingerprintMobile)
        #expect(alice.nextRunAt == "2026-12-08T10:23:00+08:00")
        let stats = try #require(alice.stats)
        #expect(stats.balance == 12345)
        #expect(stats.level == "2")
        #expect(stats.status == "partial")
        #expect(stats.lastRunAt == "2026-11-30T01:12:00Z")
        #expect(stats.lastCollected == 35)
        #expect(stats.lastSuccess == false)
        #expect(stats.lastError.isEmpty)
        #expect(stats.totalCollected == 4210)
        #expect(stats.runs == 87)
        let tasks = try #require(stats.tasks)
        #expect(
            tasks.counts == TaskCounts(incomplete: 2, completed: 3, unavailable: 1, notApplicable: 1))
        #expect(tasks.items.count == 7)
        #expect(tasks.items[0].activity == "daily-set")
        #expect(tasks.items[0].category == .incomplete)
        #expect(tasks.items[0].title == "Fixture quiz")
        #expect(tasks.items[0].points == 10)
        #expect(tasks.items[1].points == nil, "没核实的点数是 null，不是 0")
        #expect(tasks.items[5].category == .unavailable)
        #expect(tasks.items[6].category == .notApplicable)
        #expect(
            stats.punchCards == [
                PunchCard(
                    title: "Fixture punch card", doneSteps: 2, totalSteps: 5, lockedSteps: 1, pointsGained: 20,
                    pointsAvailable: 50, complete: false)
            ])
    }

    @Test("没有密码也没有统计的账号：stats 是 nil，代理是 nil")
    func decodeAccountWithoutStats() throws {
        let bob = try #require(try decode("overview-default.json").accounts.last)
        #expect(!bob.hasPassword)
        #expect(!bob.hasTotp)
        #expect(bob.proxy == nil)
        #expect(bob.stats == nil)
        #expect(bob.nextRunAt.isEmpty)
    }

    @Test("运行记录：每一轮的结果与每个账号的结果，null 的积分与没做完的数量读成 nil")
    func decodeHistory() throws {
        let history = try decode("overview-default.json").history
        #expect(history[0].status == "partial")
        #expect(history[0].collected == 35)
        #expect(history[0].startedAt == "2026-12-07T01:00:00Z")
        #expect(history[0].endedAt == "2026-12-07T01:21:00Z")
        #expect(
            history[0].accounts == [
                HistoryAccount(
                    email: "alice@example.test", status: "partial", balance: 12345, collected: 35, error: "",
                    incomplete: 2)
            ])
        #expect(history[1].collected == nil)
        #expect(history[1].accounts[0].balance == nil)
        #expect(history[1].accounts[0].incomplete == nil)
        #expect(history[1].accounts[0].error == "Login failed: fixture")
    }

    @Test("正在运行：服务状态是 running，这一轮的进度都读到了")
    func decodeRunning() throws {
        let overview = try decode("overview-running.json")
        #expect(overview.service.state == .running)
        let run = try #require(overview.run)
        #expect(run.runID == "fixture-run-3")
        #expect(run.operation == "run")
        #expect(run.status == "running")
        #expect(run.startedAt == "2026-12-08T01:00:00Z")
        #expect(run.endedAt.isEmpty)
        #expect(!run.finished)
        #expect(run.accountsTotal == 2)
        #expect(run.accountsSeen == 1)
        #expect(run.collected == 15)
        #expect(run.currentAccount == "alice@example.test")
    }

    @Test("有待应用的账号变更：pending_apply 读成真")
    func decodePending() throws {
        #expect(try decode("overview-pending.json").pendingApply)
    }

    @Test("有新版本：update_available 为真，发布页在脚本的仓库里")
    func decodeUpdate() throws {
        let release = try decode("overview-update.json").release
        #expect(release.updateAvailable == true)
        #expect(release.latest == "3.2.0")
        #expect(RewardsRelease.safeURL(release.url) != nil)
    }

    @Test("账号失败的夹具：错误、没有明细、版本检测失败、有几块数据没读到、有错误日志")
    func decodeFailure() throws {
        let overview = try decode("overview-error.json")
        let stats = try #require(overview.accounts.first?.stats)
        #expect(stats.status == "failed")
        #expect(stats.lastError == "Login failed: fixture")
        #expect(stats.tasks == nil, "没有任务明细是 null")
        #expect(stats.punchCards.isEmpty)
        #expect(overview.release.updateAvailable == nil, "还没检测成功时 update_available 是 null")
        #expect(overview.release.error == "request timed out")
        #expect(overview.release.errorAt == "2026-12-08T00:00:05Z")
        #expect(overview.degraded == ["history"])
        #expect(overview.errors.map(\.id) == [11, 12])
        #expect(overview.errors[0].level == "error")
        #expect(overview.errors[0].user == "bob@example.test")
        #expect(overview.errors[0].platform == "desktop")
        #expect(overview.errors[0].title == "login")
        #expect(overview.errors[0].message == "Login failed: fixture")
    }

    @Test("没有账号：账号与记录都是空数组，定时关着")
    func decodeEmpty() throws {
        let overview = try decode("overview-empty.json")
        #expect(overview.accounts.isEmpty)
        #expect(overview.history.isEmpty)
        #expect(overview.schedule?.enabled == false)
    }

    @Test("容器自带的 cron 还开着：legacy_cron 有值")
    func decodeLegacy() throws {
        let schedule = try #require(try decode("overview-legacy.json").schedule)
        #expect(!schedule.enabled)
        #expect(schedule.legacyCron == "0 9 * * *")
    }

    @Test("服务没装：installed 为假，没有计划")
    func decodeNotInstalled() throws {
        let overview = try decode("overview-not-installed.json")
        #expect(!overview.installed)
        #expect(overview.schedule == nil)
        #expect(overview.service.uptimeSec == nil)
        #expect(overview.service.state == .unknown)
    }

    @Test("服务连不上：reachable 为假，带着固定的提示")
    func decodeUnreachable() throws {
        let service = try decode("overview-unreachable.json").service
        #expect(!service.reachable)
        #expect(service.error == "连不上 Rewards 服务，请确认容器正在运行")
    }

    // MARK: 账号与定时的回应

    private struct AccountEnvelope: Decodable { let data: Account }
    private struct SecretsEnvelope: Decodable { let data: AccountSecrets }
    private struct ScheduleEnvelope: Decodable { let data: Schedule }

    @Test("新增账号的回应：存下的设置都读到了，还没有统计、代理为空")
    func decodeCreatedAccount() throws {
        let account = try Fixture.decode(AccountEnvelope.self, from: "rewards/account-created.json").data
        #expect(account.index == 3)
        #expect(account.email == "carol@example.test")
        #expect(account.hasPassword)
        #expect(!account.hasTotp)
        #expect(account.recoveryEmail.isEmpty)
        #expect(account.geoLocale == "auto")
        #expect(account.langCode == "en")
        #expect(account.proxy == nil)
        #expect(account.saveFingerprintDesktop)
        #expect(account.saveFingerprintMobile)
        #expect(account.nextRunAt.isEmpty)
        #expect(account.stats == nil)
    }

    @Test("修改账号的回应：带着代理，但没有统计")
    func decodeUpdatedAccount() throws {
        let account = try Fixture.decode(AccountEnvelope.self, from: "rewards/account-updated.json").data
        #expect(account.index == 1)
        #expect(account.hasTotp)
        #expect(
            account.proxy
                == AccountProxy(
                    url: "http://127.0.0.1", port: 8080, username: "fixture-user", hasPassword: true, http: true))
        #expect(account.stats == nil)
    }

    @Test("密码类三项的回应：三个字段各落到各的属性上")
    func decodeSecrets() throws {
        let secrets = try Fixture.decode(SecretsEnvelope.self, from: "rewards/account-secrets.json").data
        #expect(secrets.password == "FixtureSecret_password")
        #expect(secrets.totpSecret == "FIXTURETOTPSECRET")
        #expect(secrets.proxyPassword == "FixtureSecret_proxy")
    }

    @Test("保存定时的回应：开关、时间段与下一次开跑的时刻")
    func decodeSavedSchedule() throws {
        let schedule = try Fixture.decode(ScheduleEnvelope.self, from: "rewards/schedule-saved.json").data
        #expect(
            schedule
                == Schedule(
                    enabled: true, startHour: 9, endHour: 11, nextAt: "2026-12-08T10:23:00+08:00", legacyCron: ""))
    }

    @Test("历史夹具：进行中的一轮没有结束时间，部分完成有的带数目、有的没有，失败带原话；错误三条")
    func decodeRichHistory() throws {
        let overview = try decode("overview-history.json")
        #expect(overview.history.map(\.runID) == ["fixture-run-4", "fixture-run-3", "fixture-run-2", "fixture-run-1"])
        let running = overview.history[0]
        #expect(running.status == "running")
        #expect(running.endedAt.isEmpty)
        #expect(running.collected == 10)
        #expect(running.accounts.map(\.balance) == [nil], "进行中的一轮还不知道余额")
        let partial = overview.history[2]
        #expect(partial.accounts.map(\.incomplete) == [2, nil])
        #expect(partial.accounts[1].error == "Some tasks did not finish: fixture")
        let failed = overview.history[3]
        #expect(failed.collected == nil)
        #expect(failed.accounts[0].collected == nil)
        #expect(failed.accounts[0].error == "Login failed: fixture")
        #expect(overview.errors.map(\.id) == [11, 12, 13])
        #expect(overview.errors[2].platform.isEmpty)
        #expect(overview.errors[2].title.isEmpty)
        #expect(overview.errors[2].user == "carol@example.test")
    }

    private struct LogsEnvelope: Decodable { let data: LogsResponse }

    @Test("日志夹具：每一条的各个字段都落到属性上，顺序是服务器给的从旧到新")
    func decodeLogs() throws {
        let logs = try Fixture.decode(LogsEnvelope.self, from: "rewards/logs.json").data.logs
        #expect(logs.count == 8)
        #expect(logs.map(\.id).first == 101)
        #expect(logs[1].ts == "2026-12-08T01:00:12Z")
        #expect(logs[1].level == "info")
        #expect(logs[1].user == "alice@example.test")
        #expect(logs[1].platform == "desktop")
        #expect(logs[1].title == "login")
        #expect(logs[1].message == "Signed in as alice@example.test")
        #expect(logs[4].level == "error")
        #expect(logs[4].platform.isEmpty)
        #expect(logs[4].title.isEmpty)
    }

    @Test("没有日志：空数组，不是 null")
    func decodeEmptyLogs() throws {
        let logs = try Fixture.decode(LogsEnvelope.self, from: "rewards/logs-empty.json").data.logs
        #expect(logs.isEmpty)
    }

    @Test("服务状态认不出就收敛成 unknown，不让整份总览读不出来")
    func unknownServiceStateFallsBack() throws {
        let json = Data(#""rebooting""#.utf8)
        #expect(try JSONDecoder().decode(ServiceState.self, from: json) == .unknown)
    }

    @Test("任务归类认不出就算「脚本不处理」，页面默认把它收起来")
    func unknownTaskCategoryFallsBack() throws {
        let json = Data(#""brand-new""#.utf8)
        #expect(try JSONDecoder().decode(TaskCategory.self, from: json) == .notApplicable)
    }
}
