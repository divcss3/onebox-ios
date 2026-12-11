import Foundation
import OneBoxCore
import Testing

@testable import ToolRewards

/// 服务卡上每一行字怎么写，对应 Web 的 `ServiceCard.test.ts` 与 `ServiceCard.vue` 里的计算属性。
struct RewardsServicePresentationTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    // MARK: 标题

    @Test("服务正在重启：自己点了应用变更，或服务报告在关闭，标题都写「正在重启」")
    func headlineWhileSettling() {
        let restarting = RewardsPresentation.headline(sampleService(), restarting: true)
        #expect(restarting == ServiceHeadline(text: "正在重启", tone: .warning))
        let shutting = RewardsPresentation.headline(sampleService(shuttingDown: true), restarting: false)
        #expect(shutting == ServiceHeadline(text: "正在重启", tone: .warning))
        #expect(RewardsPresentation.isSettling(sampleService(shuttingDown: true), restarting: false))
        #expect(!RewardsPresentation.isSettling(sampleService(), restarting: false))
    }

    @Test("连不上服务：写「服务未连接」，红色")
    func headlineWhenDisconnected() {
        let service = sampleService(reachable: false, state: .unknown, error: "连不上")
        #expect(
            RewardsPresentation.headline(service, restarting: false)
                == ServiceHeadline(text: "服务未连接", tone: .danger))
    }

    @Test(
        "各种运行状态的标题与语气",
        arguments: [
            (ServiceState.running, "正在运行任务", RewardsTone.success),
            (.starting, "任务启动中", .success),
            (.stopping, "任务停止中", .warning),
            (.idle, "空闲", .success),
            (.unknown, "状态未知", .warning),
        ])
    func headlineForEachState(state: ServiceState, text: String, tone: RewardsTone) {
        #expect(
            RewardsPresentation.headline(sampleService(state: state), restarting: false)
                == ServiceHeadline(text: text, tone: tone))
    }

    // MARK: 版本与已运行的时间

    @Test("标题下一行是脚本版本与已运行的时间")
    func detailShowsTheVersionAndUptime() {
        #expect(RewardsPresentation.detail(sampleService()) == "Rewards 5.0.0 · 已运行 1 小时")
        #expect(RewardsPresentation.detail(sampleService(uptimeSec: 93784)) == "Rewards 5.0.0 · 已运行 1 天 2 小时")
    }

    @Test("不知道已运行多久就只写版本")
    func detailWithoutUptime() {
        #expect(RewardsPresentation.detail(sampleService(uptimeSec: nil)) == "Rewards 5.0.0")
    }

    @Test("连不上时这一行是服务器给的固定提示")
    func detailWhenUnreachable() {
        #expect(
            RewardsPresentation.detail(sampleService(reachable: false, state: .unknown, error: "连不上 Rewards 服务"))
                == "连不上 Rewards 服务")
    }

    // MARK: 版本提示

    @Test("有新版本：给出发布页的链接")
    func updateLink() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(latest: "5.0.2", url: githubReleases + "5.0.2", updateAvailable: true), timeZone: zone)
        #expect(line.mode == .update)
        #expect(line.text == "有新版本 v5.0.2")
        #expect(line.link == URL(string: githubReleases + "5.0.2"))
        #expect(line.checked == "检测于 2026-11-25 08:00")
    }

    @Test("发布页不在脚本的仓库里就不给链接，只留文字")
    func externalURLsAreNotLinks() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(latest: "9.9.9", url: "https://evil.example/releases/tag/9.9.9", updateAvailable: true))
        #expect(line.link == nil)
        #expect(line.text.contains("有新版本"))
    }

    @Test("链接只认脚本仓库的前缀：别家的仓库、不同的协议、前缀相似的地址都不行")
    func onlyTheScriptsRepositoryIsLinkable() {
        #expect(RewardsRelease.safeURL(githubReleases + "5.0.1") != nil)
        #expect(
            RewardsRelease.safeURL("http://github.com/TheNetsky/Microsoft-Rewards-Script/releases/tag/5.0.1") == nil)
        #expect(RewardsRelease.safeURL("https://github.com/TheNetsky/Microsoft-Rewards-Script-fork/releases") == nil)
        #expect(RewardsRelease.safeURL("https://github.com.evil.example/TheNetsky/Microsoft-Rewards-Script/") == nil)
        #expect(RewardsRelease.safeURL("") == nil)
    }

    @Test("已是最新：一句低调的话，检测时间放在旁边")
    func alreadyCurrent() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(latest: "5.0.0", updateAvailable: false), timeZone: zone)
        #expect(line.mode == .current)
        #expect(line.text == "已是最新")
        #expect(line.checked.hasPrefix("检测于"))
    }

    @Test("不知道运行中的版本时只说最新是哪一版，没有链接")
    func latestOnlyWhenTheRunningVersionIsUnknown() {
        let line = RewardsPresentation.releaseLine(sampleRelease(latest: "5.0.2", updateAvailable: nil))
        #expect(line.mode == .latestOnly)
        #expect(line.text == "最新 v5.0.2")
        #expect(line.link == nil)
    }

    @Test("还没检测成功：写「尚未检测更新」，失败原因是低调的一行，带上时间")
    func pendingWithASoftError() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(
                latest: "", url: "", checkedAt: "", error: "GitHub 返回 403", errorAt: "2026-11-25T08:05:00+08:00",
                updateAvailable: nil), timeZone: zone)
        #expect(line.mode == .pending)
        #expect(line.text == "尚未检测更新")
        #expect(line.error == "GitHub 返回 403 · 2026-11-25 08:05")
        #expect(line.checked.isEmpty)
    }

    @Test("检测过但没读到任何版本：仍是「尚未检测更新」，不写「检测于」（与 Web 一致）")
    func checkedButNothingFoundStaysPending() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(
                latest: "", url: "", checkedAt: "2026-11-25T08:00:00+08:00", error: "", errorAt: "",
                updateAvailable: nil), timeZone: zone)
        #expect(line.mode == .pending)
        #expect(line.text == "尚未检测更新")
        #expect(line.checked.isEmpty)
    }

    @Test("检测失败没有时间时，只写原因")
    func pendingErrorWithoutATime() {
        let line = RewardsPresentation.releaseLine(
            sampleRelease(latest: "", url: "", checkedAt: "", error: "超时", errorAt: "", updateAvailable: nil))
        #expect(line.error == "超时")
    }

    @Test("检测失败的提示只在「尚未检测」时写：已有结果就不再提它")
    func theErrorIsOnlyWrittenWhilePending() {
        let line = RewardsPresentation.releaseLine(sampleRelease(error: "超时", errorAt: "2026-11-25T08:05:00+08:00"))
        #expect(line.error.isEmpty)
    }

    // MARK: 进度

    @Test("没有在跑的就没有进度；跑完了也没有")
    func noProgressWithoutARunningRun() {
        #expect(RewardsPresentation.progress(nil).isEmpty)
        #expect(RewardsPresentation.progress(sampleRun(status: "completed", finished: true)).isEmpty)
    }

    @Test("进度写成：正在处理谁、已处理几个、本轮已获得多少")
    func progressText() {
        #expect(
            RewardsPresentation.progress(sampleRun())
                == "正在处理 user1@example.test · 已处理 1/3 个账号 · 本轮已获得 +15 分")
    }

    @Test("脚本没给的部分不写：没有当前账号、没有总数、没有积分")
    func progressLeavesOutWhatTheScriptDidNotSay() {
        #expect(
            RewardsPresentation.progress(sampleRun(accountsTotal: nil, accountsSeen: nil, collected: nil))
                == "正在处理 user1@example.test")
        #expect(
            RewardsPresentation.progress(sampleRun(collected: 0, currentAccount: ""))
                == "已处理 1/3 个账号 · 本轮已获得 0 分")
        #expect(
            RewardsPresentation.progress(
                sampleRun(accountsTotal: nil, accountsSeen: 1, collected: nil, currentAccount: "")
            )
            .isEmpty)
    }

    // MARK: 待应用与定时

    @Test("待应用的提示：任务还在跑时多一句为什么暂时不能应用")
    func pendingNote() {
        let base = "账号有变更还没生效。点「应用变更」会重启 Rewards 服务（几秒钟），重启后按新的账号运行。"
        #expect(RewardsPresentation.pendingNote(canApply: true) == base)
        #expect(RewardsPresentation.pendingNote(canApply: false) == base + "任务运行结束后才能应用。")
    }

    @Test("定时开着：时间段、北京时间、每个账号各挑一个时刻、今天最早几点")
    func scheduleWhenOn() {
        #expect(
            RewardsPresentation.scheduleText(sampleSchedule())
                == "每天 7–9 点之间随机（北京时间），每个账号各挑一个时刻，今天最早 08:23 开始")
    }

    @Test("今天没有要开跑的账号就不写「今天最早」")
    func scheduleWithoutANextTime() {
        #expect(
            RewardsPresentation.scheduleText(sampleSchedule(nextAt: ""))
                == "每天 7–9 点之间随机（北京时间），每个账号各挑一个时刻")
    }

    @Test("定时关着：写「已关闭」；容器自带的 cron 还开着就如实说")
    func scheduleWhenOff() {
        #expect(RewardsPresentation.scheduleText(sampleSchedule(enabled: false, nextAt: "")) == "已关闭")
        #expect(
            RewardsPresentation.scheduleText(sampleSchedule(enabled: false, nextAt: "", legacyCron: "0 9 * * *"))
                == "每天 09:00（容器自带，固定时刻）")
    }

    @Test("容器自带的 cron 开着时提醒：定时开着说会另外再跑一次，关着说怎么换成时间段")
    func legacyNote() {
        #expect(RewardsPresentation.legacyNote(sampleSchedule()).isEmpty)
        let both = RewardsPresentation.legacyNote(sampleSchedule(legacyCron: "0 9 * * *"))
        #expect(both.contains("每天 09:00"))
        #expect(both.contains("另外再跑一次"))
        let only = RewardsPresentation.legacyNote(sampleSchedule(enabled: false, nextAt: "", legacyCron: "0 9 * * *"))
        #expect(only.contains("选「开启」并保存"))
    }
}

/// 一张账号卡上每一行字怎么写，对应 Web 的 `AccountRow.test.ts`。
struct RewardsAccountPresentationTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!
    /// now 是北京时间 2026-12-08 10:00，「今天」的判断以它为准。
    private let now = DateParsing.iso8601("2026-12-08T02:00:00Z")!
    private let todayRun = "2026-12-08T01:00:00Z"

    private func presentation(_ account: Account) -> AccountPresentation {
        AccountPresentation(account, now: now, timeZone: zone)
    }

    @Test("邮箱、积分与上次运行：积分带千分位，获得的点数带加号，结果是状态词")
    func showsTheBalanceAndTheLastRun() throws {
        let view = presentation(
            sampleAccount(
                1, stats: sampleStats(balance: 9876, lastRunAt: "2026-11-21T07:00:00Z", totalCollected: 0, runs: 1)))
        #expect(view.balance == "9,876")
        let last = try #require(view.lastRun)
        #expect(last.time == "上次运行 2026-11-21 15:00")
        #expect(last.gain == "获得 +35 分")
        #expect(last.status == "completed")
    }

    @Test("积分还不知道时写破折号，没有运行记录时没有上次运行")
    func unknownBalanceAndNoRuns() {
        let view = presentation(sampleAccount())
        #expect(view.balance == "—")
        #expect(view.lastRun == nil)
        #expect(view.nextRun.isEmpty)
    }

    @Test("定时运行今天给这个账号挑的时刻：按北京时间的钟点写")
    func nextRun() {
        #expect(presentation(sampleAccount(nextRunAt: "2026-11-25T08:23:41+08:00")).nextRun == "计划今天 08:23 运行")
    }

    @Test("没有保存密码要提醒；真正的失败写成红色的错误，积分不知道就是破折号")
    func warnsAboutMissingPasswordAndRealFailures() {
        let view = presentation(
            sampleAccount(
                hasPassword: false,
                stats: sampleStats(
                    balance: nil, status: "failed", lastCollected: nil, lastSuccess: false, lastError: "登录被拒绝",
                    totalCollected: 0, runs: 1)))
        #expect(view.missingPassword)
        #expect(view.failedError == "登录被拒绝")
        #expect(view.quietError.isEmpty)
        #expect(view.balance == "—")
        #expect(view.lastRun?.gain == "获得 — 分")
    }

    @Test("脚本的资料写成：账号序号、地区、语言、两步验证、代理（不带协议）")
    func describesTheLocaleTwoStepAndProxy() {
        let view = presentation(
            sampleAccount(
                2, hasTotp: true, geoLocale: "CN", langCode: "zh-CN",
                proxy: AccountProxy(url: "http://10.0.0.2", port: 8080, username: "", hasPassword: false, http: false)))
        #expect(view.meta == "账号 2 · 地区 CN · 语言 zh-CN · 两步验证 · 代理 10.0.0.2:8080")
        #expect(!view.meta.contains("http://"))
    }

    @Test("没有两步验证与代理时，资料只有前三项")
    func plainMeta() {
        #expect(presentation(sampleAccount(3)).meta == "账号 3 · 地区 auto · 语言 en")
    }

    // MARK: 部分完成

    private let english = "Punchcard child: step incomplete; Mobile search quota: quota unavailable"

    private func partial(
        level: String = "", tasks: AccountTasks?? = nil, punchCards: [PunchCard] = [], lastRunAt: String? = nil
    ) -> Account {
        let defaultTasks = tasksOf([
            sampleTask(activity: "daily-check-in", platform: "mobile"),
            incompleteTask(activity: "punchcard-child", platform: "desktop"),
        ])
        return sampleAccount(
            1,
            stats: sampleStats(
                level: level, status: "partial", lastRunAt: lastRunAt ?? todayRun, lastSuccess: false,
                lastError: english, tasks: tasks ?? defaultTasks, punchCards: punchCards))
    }

    @Test("部分完成：脚本跑完了、有任务没做完，不是出错；有明细时那串英文错误不再显示")
    func partialIsNotAFailure() {
        let view = presentation(partial())
        #expect(view.isPartial)
        #expect(view.failedError.isEmpty)
        #expect(view.quietError.isEmpty, "有任务明细时，英文错误只是明细的重复")
        #expect(view.partialNote.contains("不是出错"))
        #expect(view.partialNote.contains("1 项"))
        #expect(view.hasDetails)
        #expect(view.hasTasks)
    }

    @Test("折叠那一行带着概要：未完成几项、已完成几项")
    func summaryForTheFoldedLine() {
        #expect(presentation(partial()).taskSummary == "未完成 1 项 · 已完成 1 项")
    }

    @Test("今天跑过叫「今日任务」，没跑过就叫「上次运行的任务」，别把昨天的结果说成今天的")
    func headingDependsOnWhetherItRanToday() {
        #expect(presentation(partial()).heading == "今日任务")
        #expect(presentation(partial(lastRunAt: "2020-01-01T07:00:00Z")).heading == "上次运行的任务")
    }

    @Test("没有任务明细的旧版脚本：说明不带数量，英文错误低调地放着、不是红色")
    func partialWithoutTaskDetails() {
        let view = presentation(partial(tasks: .some(nil)))
        #expect(view.partialNote.contains("不是出错"))
        #expect(view.partialNote.firstMatch(of: #/[0-9] 项/#) == nil)
        #expect(view.quietError == english)
        #expect(view.failedError.isEmpty)
        #expect(view.hasDetails)
        #expect(!view.hasTasks)
        #expect(view.taskSummary.isEmpty)
    }

    @Test("1 级账号的手机搜索额度读不到：告诉它通常没有这一项")
    func levelOneAccountHint() {
        let view = presentation(
            partial(
                level: "1",
                tasks: .some(
                    tasksOf([
                        incompleteTask(
                            activity: "mobile-search-quota", platform: "desktop", reason: "quota-unavailable")
                    ]))))
        #expect(view.groups.incomplete[0].hint.contains("1 级账号通常没有这一项"))
    }

    @Test("账号拿着打卡卡片就有可展开的内容")
    func punchCardsAreDetails() {
        let view = presentation(partial(punchCards: [samplePunchCard()]))
        #expect(view.punchCards.map(\.title) == ["充分利用十一月"])
    }

    @Test("只有打卡卡片、没有别的明细的账号，也有可展开的内容")
    func onlyPunchCardsStillFold() {
        let withCard = presentation(
            sampleAccount(stats: sampleStats(status: "completed", tasks: nil, punchCards: [samplePunchCard()])))
        #expect(withCard.hasDetails)
        #expect(!withCard.hasTasks)
        let without = presentation(sampleAccount(stats: sampleStats(status: "completed", tasks: nil)))
        #expect(!without.hasDetails)
    }

    @Test("真正的失败仍是红色错误，没有部分完成的说明；跑完的任务照样收在折叠里")
    func aRealFailureStaysRedAndKeepsItsTasks() {
        let view = presentation(
            sampleAccount(
                stats: sampleStats(status: "failed", lastError: "登录被拒绝", tasks: tasksOf([sampleTask()]))))
        #expect(view.failedError == "登录被拒绝")
        #expect(!view.isPartial)
        #expect(view.hasDetails)
        #expect(view.groups.completed.count == 1)
    }

    @Test("完全没有运行明细的账号：没有折叠")
    func nothingToFoldWithoutDetails() {
        let view = presentation(sampleAccount(stats: sampleStats(tasks: nil)))
        #expect(!view.hasDetails)
    }

    @Test("没有明细的失败：错误是红色的，也没有折叠里的东西")
    func aFailureWithoutDetails() {
        let view = presentation(sampleAccount(stats: sampleStats(status: "failed", lastError: "登录被拒绝", tasks: nil)))
        #expect(view.failedError == "登录被拒绝")
        #expect(!view.hasDetails, "红色错误在折叠外面，折叠里没有别的东西")
    }
}
