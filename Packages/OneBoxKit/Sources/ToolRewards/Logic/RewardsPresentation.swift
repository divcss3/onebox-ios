import Foundation
import OneBoxCore

/// ServiceHeadline 是服务卡上的标题与色点。
public struct ServiceHeadline: Sendable, Equatable {
    public let text: String
    /// tone 决定色点：绿是正常（空闲、运行中）、橙是在过渡（重启、停止中、不知道）、红是连不上。
    public let tone: RewardsTone
}

/// ReleaseLine 是服务卡上版本提示那一行。
public struct ReleaseLine: Sendable, Equatable {
    public let mode: RewardsRelease.Mode
    /// text 是主文字：有新版本、已是最新、最新、尚未检测更新。
    public let text: String
    /// link 只在有新版本、且发布页确实在脚本的仓库里时才有。
    public let link: URL?
    /// checked 是「检测于 …」；还没检测过是空串。
    public let checked: String
    /// error 是检测失败的软提示（尚未检测更新时才写）；没有是空串。
    public let error: String
}

/// RewardsPresentation 是服务卡上一行行文字的写法，口径逐条对应 Web 的 `ServiceCard.vue`。
public enum RewardsPresentation {
    /// isSettling 说服务正在重启：页面刚发出「应用变更」，或服务自己报告在关闭。
    public static func isSettling(_ service: Service, restarting: Bool) -> Bool {
        restarting || service.shuttingDown
    }

    public static func headline(_ service: Service, restarting: Bool) -> ServiceHeadline {
        if isSettling(service, restarting: restarting) {
            return ServiceHeadline(text: RewardsMessages.headlineRestarting, tone: .warning)
        }
        if !service.reachable {
            return ServiceHeadline(text: RewardsMessages.headlineDisconnected, tone: .danger)
        }
        switch service.state {
        case .running: return ServiceHeadline(text: RewardsMessages.headlineRunning, tone: .success)
        case .starting: return ServiceHeadline(text: RewardsMessages.headlineStarting, tone: .success)
        case .stopping: return ServiceHeadline(text: RewardsMessages.headlineStopping, tone: .warning)
        case .idle: return ServiceHeadline(text: RewardsMessages.headlineIdle, tone: .success)
        case .unknown: return ServiceHeadline(text: RewardsMessages.headlineUnknown, tone: .warning)
        }
    }

    /// detail 是标题下面的一行：连不上时是服务器给的固定提示；否则是版本与已运行的时间。
    public static func detail(_ service: Service) -> String {
        if !service.reachable { return service.error }
        var parts = [RewardsMessages.detail(version: service.version)]
        if let uptime = service.uptimeSec {
            parts.append(RewardsMessages.uptime(Format.duration(Double(uptime))))
        }
        return parts.joined(separator: " · ")
    }

    public static func releaseLine(_ release: Release, timeZone: TimeZone = .current) -> ReleaseLine {
        let mode = RewardsRelease.mode(of: release)
        let checked =
            release.checkedAt.isEmpty
            ? "" : RewardsMessages.releaseChecked(Format.dateTime(release.checkedAt, timeZone: timeZone))
        let text: String
        switch mode {
        case .update: text = RewardsMessages.releaseUpdate(release.latest)
        case .current: text = RewardsMessages.releaseCurrent
        case .latestOnly: text = RewardsMessages.releaseLatest(release.latest)
        case .pending: text = RewardsMessages.releasePending
        }
        var error = ""
        if mode == .pending, !release.error.isEmpty {
            error =
                release.errorAt.isEmpty
                ? release.error : "\(release.error) · \(Format.dateTime(release.errorAt, timeZone: timeZone))"
        }
        return ReleaseLine(
            mode: mode, text: text, link: mode == .update ? RewardsRelease.safeURL(release.url) : nil,
            checked: mode == .pending ? "" : checked, error: error)
    }

    /// pendingNote 是「账号有变更还没生效」那段提示；任务还在跑时多一句为什么暂时不能应用。
    public static func pendingNote(canApply: Bool) -> String {
        RewardsMessages.pendingNote + (canApply ? "" : RewardsMessages.pendingBlocked)
    }

    /// progress 是正在进行的这一轮的进度；没有在跑的就是空串。
    public static func progress(_ run: RunSummary?) -> String {
        guard let run, !run.finished else { return "" }
        var parts: [String] = []
        if !run.currentAccount.isEmpty { parts.append(RewardsMessages.progressProcessing(run.currentAccount)) }
        if let total = run.accountsTotal, let seen = run.accountsSeen {
            parts.append(RewardsMessages.progressSeen(seen, of: total))
        }
        if let collected = run.collected {
            parts.append(RewardsMessages.progressCollected(RewardsFormat.gain(collected)))
        }
        return parts.joined(separator: " · ")
    }

    /// scheduleText 是定时运行那一行。容器自带的 cron 还开着时，实际会按它的固定时刻跑，
    /// 所以关着时间段时也要如实说出来，不能写「已关闭」。
    public static func scheduleText(_ schedule: Schedule) -> String {
        if schedule.enabled {
            return RewardsMessages.scheduleWindow(
                RewardsSchedule.describeWindow(start: schedule.startHour, end: schedule.endHour),
                next: RewardsSchedule.nextClock(schedule.nextAt))
        }
        return schedule.legacyCron.isEmpty
            ? RewardsMessages.scheduleOff
            : RewardsMessages.scheduleLegacy(RewardsSchedule.describeCron(schedule.legacyCron))
    }

    /// legacyNote 提醒容器自带的固定时刻 cron 还开着；没有就是空串。
    public static func legacyNote(_ schedule: Schedule) -> String {
        if schedule.legacyCron.isEmpty { return "" }
        return schedule.enabled
            ? RewardsMessages.legacyActive(RewardsSchedule.describeCron(schedule.legacyCron))
            : RewardsMessages.legacyInactive
    }
}

/// AccountPresentation 是一张账号卡上要写的东西：把脚本给的数据整理成页面上的行，卡片本身只管摆。
public struct AccountPresentation: Sendable, Equatable {
    /// LastRun 是「上次运行 … 获得 +N 分」那一行；还没跑过就没有。
    public struct LastRun: Sendable, Equatable {
        public let time: String
        public let gain: String
        /// status 是脚本给的结果词，空串表示不写徽标。
        public let status: String
    }

    public let meta: String
    public let balance: String
    public let missingPassword: Bool
    public let lastRun: LastRun?
    /// nextRun 是「计划今天 08:23 运行」；今天没有要跑的是空串。
    public let nextRun: String
    /// failedError 是真正失败（登录被拒、被中断）时的错误，红色、留在折叠外面。
    public let failedError: String
    /// quietError 是脚本的英文说明：没有任务明细、又不是失败时才写，低调地放进折叠。
    public let quietError: String
    public let isPartial: Bool
    public let partialNote: String
    /// heading 是任务区块的标题：今天跑过是「今日任务」，否则是「上次运行的任务」，别把昨天的结果说成今天的。
    public let heading: String
    public let taskSummary: String
    public let groups: TaskGroups
    public let punchCards: [PunchCardLine]
    public let hasTasks: Bool
    /// hasDetails 为假时整个折叠都不出现。
    public let hasDetails: Bool

    public init(_ account: Account, now: Date = Date(), timeZone: TimeZone = .current) {
        let stats = account.stats
        var meta = RewardsMessages.accountMeta(index: account.index, geo: account.geoLocale, lang: account.langCode)
        if account.hasTotp { meta += " · " + RewardsMessages.twoStep }
        if let proxy = account.proxy {
            meta += " · " + RewardsMessages.proxyMeta(RewardsFormat.proxyLabel(url: proxy.url, port: proxy.port))
        }
        self.meta = meta
        balance = RewardsFormat.points(stats?.balance)
        missingPassword = !account.hasPassword
        if let stats, !stats.lastRunAt.isEmpty {
            lastRun = LastRun(
                time: RewardsMessages.lastRun(Format.dateTime(stats.lastRunAt, timeZone: timeZone)),
                gain: RewardsMessages.lastGain(RewardsFormat.gain(stats.lastCollected)), status: stats.status)
        } else {
            lastRun = nil
        }
        let next = RewardsSchedule.nextClock(account.nextRunAt)
        nextRun = next.isEmpty ? "" : RewardsMessages.nextRun(next)

        let status = stats?.status ?? ""
        // 真正的失败（登录被拒、被中断）才用红色；「部分完成」是脚本跑完了、有些任务没做完，不是出错。
        let failed = RewardsStatus.describe(status).tone == .danger
        isPartial = status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "partial"
        let tasks = stats?.tasks
        // 有任务明细时，脚本给的那串英文错误只是明细的重复，不再显示；没有明细（旧版脚本）时才退而求其次，且不用红色。
        let rawError = stats?.lastError ?? ""
        let shown = rawError.isEmpty ? "" : (failed || tasks == nil ? rawError : "")
        failedError = failed ? shown : ""
        quietError = failed ? "" : shown
        partialNote = RewardsMessages.partialNote(incomplete: tasks?.counts.incomplete ?? 0)
        // 脚本只给最近一次运行的明细；今天还没跑过时不能把昨天的结果叫「今日任务」。
        heading =
            RewardsFormat.isToday(stats?.lastRunAt ?? "", now: now, timeZone: timeZone)
            ? RewardsMessages.todayTasks : RewardsMessages.lastRunTasks
        taskSummary = tasks.map { RewardsTasks.summarize($0.counts) } ?? ""
        groups = tasks.map { RewardsTasks.describe($0, level: stats?.level ?? "") } ?? TaskGroups()
        punchCards = (stats?.punchCards ?? []).map { RewardsTasks.describe($0) }
        hasTasks = !(tasks?.items.isEmpty ?? true)
        hasDetails = isPartial || !quietError.isEmpty || hasTasks || !punchCards.isEmpty
    }
}
