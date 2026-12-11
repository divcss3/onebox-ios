import Testing

@testable import ToolRewards

/// 任务明细怎么整理成页面上的行，逐条对应 Web 的 `tasks.test.ts`。
struct RewardsTasksTests {
    @Test("任务名翻成中文，并写明跑在哪种设备上")
    func namesATaskInChineseAndSaysWhichDevice() {
        let groups = RewardsTasks.describe(
            tasksOf([sampleTask(activity: "daily-check-in", platform: "mobile")]), level: "2")
        #expect(groups.completed.count == 1)
        let line = groups.completed[0]
        #expect(line.name == "每日签到")
        #expect(line.device == "手机")
        #expect(line.category == .completed)
    }

    @Test("认不出的任务先用脚本自己的英文标签，再用任务名，别让这一行消失")
    func fallsBackToTheScriptsOwnLabelThenTheID() {
        let groups = RewardsTasks.describe(
            tasksOf([
                sampleTask(activity: "brand-new-task", label: "Brand new task"),
                sampleTask(activity: "other-new-task", label: ""),
            ]), level: "2")
        #expect(groups.completed.map(\.name) == ["Brand new task", "other-new-task"])
    }

    @Test("分成没做完、做完了，以及账号没有或脚本不处理的")
    func splitsIntoNotDoneDoneAndTheOnesNobodyCanDo() {
        let groups = RewardsTasks.describe(
            tasksOf([
                incompleteTask(activity: "punchcard-child"),
                sampleTask(activity: "daily-set", category: .completed),
                sampleTask(activity: "doActivateSearchPerk", category: .unavailable, reason: "perk-unavailable"),
                sampleTask(
                    activity: "more-promotions", platform: "mobile", category: .notApplicable,
                    reason: "unsupported-promotion-type"),
            ]), level: "2")
        #expect(groups.incomplete.map(\.name) == ["打卡卡片的步骤"])
        #expect(groups.completed.map(\.name) == ["每日任务集"])
        #expect(groups.other.map(\.name) == ["搜索加成", "更多活动"])
        #expect(groups.other.map(\.note) == ["账号没有", "脚本不处理"])
    }

    @Test("完全相同的任务合并成一行并数个数；标题不同的分开，点数加起来")
    func foldsIdenticalTasksAndKeepsDifferentTitlesApart() {
        let same = sampleTask(
            activity: "more-promotions", platform: "desktop", reason: "offer-complete", title: "完成此拼图", points: 10)
        let other = sampleTask(
            activity: "more-promotions", platform: "desktop", reason: "offer-complete", title: "每日一问", points: 5)
        let groups = RewardsTasks.describe(tasksOf([same, same, same, other]), level: "2")
        #expect(groups.completed.map(\.title) == ["完成此拼图", "每日一问"])
        #expect(groups.completed.map(\.count) == [3, 1])
        #expect(groups.completed.map(\.points) == [30, 5])
    }

    @Test("没核实的点数不会变成 0")
    func doesNotTurnUnverifiedPointsIntoZero() {
        let groups = RewardsTasks.describe(
            tasksOf([
                sampleTask(activity: "app-reward", points: nil),
                sampleTask(activity: "app-reward", points: nil),
            ]), level: "2")
        #expect(groups.completed[0].count == 2)
        #expect(groups.completed[0].points == nil)
    }

    @Test("有一项核实了、一项没核实：合并后只算核实的")
    func addsOnlyTheVerifiedPoints() {
        let groups = RewardsTasks.describe(
            tasksOf([
                sampleTask(activity: "app-reward", points: nil),
                sampleTask(activity: "app-reward", points: 5),
            ]), level: "2")
        #expect(groups.completed[0].points == 5)
    }

    @Test("没做完的缘由用大白话写出来，不带英文单词")
    func explainsWhyAStepIsNotDoneInPlainChinese() {
        let groups = RewardsTasks.describe(
            tasksOf([incompleteTask(activity: "punchcard-child", reason: "step-incomplete")]), level: "2")
        let hint = groups.incomplete[0].hint
        #expect(hint.contains("打卡"))
        #expect(hint.firstMatch(of: #/[a-z]{4,}/#.ignoresCase()) == nil)
    }

    @Test("1 级账号手机搜索读不到通常是没有这一项；别的等级不这么说")
    func levelOneAccountsUsuallyHaveNoMobileSearch() {
        let quota = incompleteTask(activity: "mobile-search-quota", platform: "desktop", reason: "quota-unavailable")
        let level1 = RewardsTasks.describe(tasksOf([quota]), level: "1").incomplete[0]
        let level2 = RewardsTasks.describe(tasksOf([quota]), level: "2").incomplete[0]
        #expect(level1.hint.contains("1 级"))
        #expect(!level2.hint.contains("1 级"))
        #expect(level2.hint.contains("手机搜索"))
    }

    @Test("桌面搜索额度读不到就是读取失败，不扯等级")
    func aDesktopQuotaFailureIsAReadFailure() {
        let quota = incompleteTask(activity: "desktop-search-quota", platform: "desktop", reason: "quota-unavailable")
        let hint = RewardsTasks.describe(tasksOf([quota]), level: "1").incomplete[0].hint
        #expect(hint == RewardsMessages.quotaUnreadable)
    }

    @Test("搜索额度的名字里已经写了手机或电脑，就不再标一次设备")
    func doesNotRepeatTheDeviceForTheQuotaTasks() {
        let groups = RewardsTasks.describe(
            tasksOf([
                incompleteTask(activity: "mobile-search-quota", platform: "desktop", reason: "quota-unavailable"),
                incompleteTask(activity: "desktop-search-quota", platform: "desktop", reason: "quota-unavailable"),
            ]), level: "2")
        #expect(groups.incomplete.map(\.name) == ["手机搜索额度", "电脑搜索额度"])
        #expect(groups.incomplete.map(\.device) == ["", ""])
    }

    @Test("页面上看起来一样的合并：额度在两个设备上各读一次，是一行、数两次")
    func foldsWhatLooksTheSameOnScreen() {
        let quota = incompleteTask(activity: "mobile-search-quota", reason: "quota-unavailable")
        let groups = RewardsTasks.describe(
            tasksOf([
                incompleteTask(activity: "mobile-search-quota", platform: "desktop", reason: "quota-unavailable"),
                incompleteTask(activity: quota.activity, platform: "mobile", reason: "quota-unavailable"),
            ]), level: "1")
        #expect(groups.incomplete.count == 1)
        #expect(groups.incomplete[0].name == "手机搜索额度")
        #expect(groups.incomplete[0].device.isEmpty)
        #expect(groups.incomplete[0].count == 2)
    }

    @Test("没做完的任务缘由认不出，就带上脚本的原话；做完了的不带")
    func showsTheScriptsOwnWordsForAnUnknownReason() {
        let groups = RewardsTasks.describe(
            tasksOf([
                incompleteTask(activity: "punchcard-child", reason: "something-new", message: "Something new happened"),
                sampleTask(activity: "daily-set", reason: "something-else", message: "Something else"),
            ]), level: "2")
        #expect(groups.incomplete[0].hint == "脚本的说明（英文）：Something new happened")
        #expect(groups.completed[0].hint.isEmpty)
    }

    @Test("没做完、缘由不认识、也没有原话：没什么可说的")
    func hasNothingToSayWithoutAMessageOrAKnownReason() {
        let groups = RewardsTasks.describe(
            tasksOf([incompleteTask(reason: "something-new", message: "")]), level: "2")
        #expect(groups.incomplete[0].hint.isEmpty)
    }

    @Test("没有任务的账号：三组都是空的")
    func isEmptyForAnAccountWithoutTasks() {
        #expect(RewardsTasks.describe(tasksOf([]), level: "2") == TaskGroups())
    }

    @Test("名字与缘由的两张表没有重复的键（重复的键会让字典字面量在运行时崩溃）")
    func theTablesHaveTheExpectedSize() {
        #expect(RewardsMessages.activityNames.count == 21)
        #expect(RewardsMessages.reasons.count == 52)
    }
}

/// 任务数量的概述。
struct RewardsTaskSummaryTests {
    @Test("没做完的在前，数量为零的不写")
    func putsWhatIsNotDoneFirstAndLeavesOutTheZeros() {
        #expect(
            RewardsTasks.summarize(TaskCounts(incomplete: 9, completed: 4, unavailable: 2, notApplicable: 5))
                == "未完成 9 项 · 已完成 4 项 · 其他 7 项")
        #expect(
            RewardsTasks.summarize(TaskCounts(incomplete: 0, completed: 3, unavailable: 0, notApplicable: 0))
                == "已完成 3 项")
    }

    @Test("什么都没有就是空串")
    func isEmptyWhenThereIsNothingToCount() {
        #expect(
            RewardsTasks.summarize(TaskCounts(incomplete: 0, completed: 0, unavailable: 0, notApplicable: 0)).isEmpty)
    }
}

/// 打卡卡片的写法。
struct RewardsPunchCardTests {
    @Test("写出进行到哪一步、还值多少分")
    func showsHowFarAlongACardIsAndWhatItIsWorth() {
        let line = RewardsTasks.describe(samplePunchCard(doneSteps: 2, totalSteps: 5, pointsAvailable: 50))
        #expect(line.title == "充分利用十一月")
        #expect(line.progress == "2 / 5 步")
        #expect(line.remaining == "可拿 50 分")
        #expect(!line.done)
    }

    @Test("做完的卡片不再说可拿多少分")
    func doesNotOfferPointsOnceTheCardIsComplete() {
        let line = RewardsTasks.describe(
            samplePunchCard(doneSteps: 5, totalSteps: 5, pointsAvailable: 0, complete: true))
        #expect(line.progress == "5 / 5 步")
        #expect(line.remaining.isEmpty)
        #expect(line.done)
    }

    @Test("还有没解锁的步骤才提")
    func mentionsStepsThatAreStillLocked() {
        #expect(RewardsTasks.describe(samplePunchCard(lockedSteps: 2)).locked == "另有 2 步还没解锁")
        #expect(RewardsTasks.describe(samplePunchCard(lockedSteps: 0)).locked.isEmpty)
        #expect(RewardsTasks.describe(samplePunchCard(lockedSteps: nil)).locked.isEmpty)
    }

    @Test("不知道的进度不编")
    func doesNotInventAProgressItDoesNotKnow() {
        #expect(RewardsTasks.describe(samplePunchCard(doneSteps: nil, totalSteps: nil)).progress.isEmpty)
        #expect(RewardsTasks.describe(samplePunchCard(doneSteps: nil, totalSteps: 5)).progress.isEmpty)
        #expect(RewardsTasks.describe(samplePunchCard(pointsAvailable: nil)).remaining.isEmpty)
    }

    @Test("脚本没给标题的卡片起个名")
    func namesACardTheScriptGaveNoTitle() {
        #expect(RewardsTasks.describe(samplePunchCard(title: "")).title == "未命名的打卡卡片")
        #expect(RewardsTasks.describe(samplePunchCard(title: "  ")).title == "未命名的打卡卡片")
    }
}
