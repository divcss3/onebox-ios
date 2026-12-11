import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// rewardsContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func rewardsContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

let networkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")

// MARK: 样例数据（明显是假的；构造方式与 Web 的 `fixtures.ts` 同一份，默认值也一样）

func sampleStats(
    balance: Int? = 12345, level: String = "", status: String = "completed",
    lastRunAt: String = "2026-11-21T07:00:00Z", lastCollected: Int? = 35, lastSuccess: Bool? = true,
    lastError: String = "", totalCollected: Int? = 700, runs: Int? = 20, tasks: AccountTasks? = nil,
    punchCards: [PunchCard] = []
) -> AccountStats {
    AccountStats(
        balance: balance, level: level, status: status, lastRunAt: lastRunAt, lastCollected: lastCollected,
        lastSuccess: lastSuccess, lastError: lastError, totalCollected: totalCollected, runs: runs, tasks: tasks,
        punchCards: punchCards)
}

func sampleTask(
    activity: String = "daily-check-in", label: String = "Daily Check-In", platform: String = "mobile",
    category: TaskCategory = .completed, reason: String = "already-complete", message: String = "Already completed",
    title: String = "", points: Int? = 0
) -> TaskItem {
    TaskItem(
        activity: activity, label: label, platform: platform, category: category, reason: reason, message: message,
        title: title, points: points)
}

/// incompleteTask 是没做完的一项：默认缘由是「步骤没做完」，没有核实到的点数。
func incompleteTask(
    activity: String = "daily-check-in", platform: String = "mobile", reason: String = "step-incomplete",
    message: String = "step incomplete", title: String = ""
) -> TaskItem {
    sampleTask(
        activity: activity, platform: platform, category: .incomplete, reason: reason, message: message, title: title,
        points: nil)
}

/// tasksOf 按条目的类别数出各类的总数，省得每个测试都手写 counts。
func tasksOf(_ items: [TaskItem], counts: TaskCounts? = nil) -> AccountTasks {
    func tally(_ category: TaskCategory) -> Int { items.filter { $0.category == category }.count }
    return AccountTasks(
        counts: counts
            ?? TaskCounts(
                incomplete: tally(.incomplete), completed: tally(.completed), unavailable: tally(.unavailable),
                notApplicable: tally(.notApplicable)),
        items: items)
}

func samplePunchCard(
    title: String = "充分利用十一月", doneSteps: Int? = 2, totalSteps: Int? = 5, lockedSteps: Int? = 0,
    pointsGained: Int? = 0, pointsAvailable: Int? = 50, complete: Bool = false
) -> PunchCard {
    PunchCard(
        title: title, doneSteps: doneSteps, totalSteps: totalSteps, lockedSteps: lockedSteps,
        pointsGained: pointsGained, pointsAvailable: pointsAvailable, complete: complete)
}

func sampleAccount(
    _ index: Int = 1, email: String? = nil, hasPassword: Bool = true, hasTotp: Bool = false,
    recoveryEmail: String = "", geoLocale: String = "auto", langCode: String = "en", proxy: AccountProxy? = nil,
    saveFingerprintDesktop: Bool = true, saveFingerprintMobile: Bool = true, nextRunAt: String = "",
    stats: AccountStats? = nil
) -> Account {
    Account(
        index: index, email: email ?? "user\(index)@example.test", hasPassword: hasPassword, hasTotp: hasTotp,
        recoveryEmail: recoveryEmail, geoLocale: geoLocale, langCode: langCode, proxy: proxy,
        saveFingerprintDesktop: saveFingerprintDesktop, saveFingerprintMobile: saveFingerprintMobile,
        nextRunAt: nextRunAt, stats: stats)
}

func sampleSecrets(
    password: String = "FixtureSecret_password", totp: String = "FIXTURETOTPSECRET",
    proxyPassword: String = "FixtureSecret_proxy"
) -> AccountSecrets {
    AccountSecrets(password: password, totpSecret: totp, proxyPassword: proxyPassword)
}

/// sampleProxy 是一个带用户名与密码的 http 代理。
func sampleProxy(url: String = "http://127.0.0.1", port: Int = 8080, username: String = "fixture-user") -> AccountProxy
{
    AccountProxy(url: url, port: port, username: username, hasPassword: true, http: true)
}

let githubReleases = "https://github.com/TheNetsky/Microsoft-Rewards-Script/releases/tag/"

func sampleRelease(
    latest: String = "5.0.1", url: String = githubReleases + "5.0.1", checkedAt: String = "2026-11-25T08:00:00+08:00",
    error: String = "", errorAt: String = "", updateAvailable: Bool? = true
) -> Release {
    Release(
        latest: latest, url: url, checkedAt: checkedAt, error: error, errorAt: errorAt,
        updateAvailable: updateAvailable)
}

func sampleService(
    reachable: Bool = true, version: String = "5.0.0", state: ServiceState = .idle, uptimeSec: Int? = 3600,
    shuttingDown: Bool = false, error: String = ""
) -> Service {
    Service(
        reachable: reachable, version: version, state: state, uptimeSec: uptimeSec, shuttingDown: shuttingDown,
        error: error)
}

func sampleSchedule(
    enabled: Bool = true, startHour: Int = 7, endHour: Int = 9, nextAt: String = "2026-11-25T08:23:41+08:00",
    legacyCron: String = ""
) -> Schedule {
    Schedule(enabled: enabled, startHour: startHour, endHour: endHour, nextAt: nextAt, legacyCron: legacyCron)
}

func sampleRun(
    runID: String = "run-1", status: String = "running", finished: Bool = false, accountsTotal: Int? = 3,
    accountsSeen: Int? = 1, collected: Int? = 15, currentAccount: String = "user1@example.test"
) -> RunSummary {
    RunSummary(
        runID: runID, operation: "rewards", status: status, startedAt: "2026-11-25T08:00:00Z", endedAt: "",
        finished: finished, accountsTotal: accountsTotal, accountsSeen: accountsSeen, collected: collected,
        currentAccount: currentAccount)
}

func sampleHistoryRun(_ id: String, status: String = "completed", accounts: [HistoryAccount]? = nil) -> HistoryRun {
    HistoryRun(
        runID: id, operation: "rewards", status: status, startedAt: "2026-11-21T07:00:00Z",
        endedAt: "2026-11-21T07:12:30Z", collected: 35,
        accounts: accounts ?? [
            HistoryAccount(
                email: "user1@example.test", status: "completed", balance: 12345, collected: 35, error: "",
                incomplete: nil)
        ])
}

func sampleLog(
    _ id: Int, level: String = "info", user: String = "MAIN", platform: String = "MAIN", title: String = "API"
) -> LogEntry {
    LogEntry(
        id: id, ts: "2026-11-21T07:00:00Z", level: level, user: user, platform: platform, title: title,
        message: "message \(id)")
}

/// sampleOverview 与 Web 的 `overview()` 一样：服务空闲、已是最新、有一个跑过的账号和一条运行记录。
func sampleOverview(
    installed: Bool = true, service: Service = sampleService(),
    release: Release = sampleRelease(
        latest: "5.0.0", url: githubReleases + "5.0.0", updateAvailable: false),
    pendingApply: Bool = false, schedule: Schedule? = sampleSchedule(), run: RunSummary? = nil,
    accounts: [Account]? = nil, history: [HistoryRun]? = nil, errors: [LogEntry] = [], degraded: [String] = []
) -> Overview {
    Overview(
        installed: installed, service: service, release: release, pendingApply: pendingApply, schedule: schedule,
        run: run, accounts: accounts ?? [sampleAccount(1, stats: sampleStats())],
        history: history ?? [sampleHistoryRun("r1")], errors: errors, degraded: degraded)
}

// MARK: 假接口

/// ScriptedRewardsAPI 是按剧本回答的假接口：每个调用各自能停在半路，也各自记下被调了几次、带什么参数。
@MainActor
final class ScriptedRewardsAPI: RewardsAPI {
    /// overviews 依次回答「读总览」，用完后一直回最后一项。回答在请求发出的那一刻就定下，挂起不改变它。
    var overviews: [Result<Overview, ApiError>]
    var runFailure: ApiError?
    var stopFailure: ApiError?
    var applyFailure: ApiError?
    /// throwsCancellation 为真时读取直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false

    let holdOverview = Hold()
    let holdRun = Hold()
    let holdStop = Hold()
    let holdApply = Hold()

    /// 账号与定时的回答：成功就回存下的样子，失败带服务器的原话。
    var createResult: Result<Account, ApiError> = .success(sampleAccount(3, email: "new@example.test"))
    var updateResult: Result<Account, ApiError> = .success(sampleAccount(1))
    var secretsResult: Result<AccountSecrets, ApiError> = .success(sampleSecrets())
    var deleteFailure: ApiError?
    var scheduleResult: Result<Schedule, ApiError> = .success(sampleSchedule())
    /// cancelsWrites 为真时账号与定时的写操作直接抛 `CancellationError`，模拟请求被取消。
    var cancelsWrites = false

    /// 日志的回答：成功就回服务器给的顺序（从旧到新），失败带服务器的原话。
    var logsResult: Result<[LogEntry], ApiError> = .success([])
    /// logsThrowsCancellation 为真时读日志直接抛 `CancellationError`，而任务本身并没有被取消。
    var logsThrowsCancellation = false
    let holdLogs = Hold()
    private(set) var logsCalls = 0

    let holdCreate = Hold()
    let holdSecrets = Hold()
    let holdUpdate = Hold()
    let holdDelete = Hold()
    let holdSchedule = Hold()

    struct Update: Equatable {
        let index: Int
        let input: AccountInput
    }

    private(set) var created: [AccountInput] = []
    private(set) var secretsReads: [Int] = []
    private(set) var updates: [Update] = []
    private(set) var deleted: [Int] = []
    private(set) var savedSchedules: [ScheduleInput] = []

    private(set) var overviewCalls = 0
    private(set) var runCalls: [Int?] = []
    private(set) var stopCalls = 0
    private(set) var applyCalls = 0

    init(overviews: [Result<Overview, ApiError>] = [.success(sampleOverview())]) {
        self.overviews = overviews
    }

    func overview() async throws -> Overview {
        let scripted = overviews[min(overviewCalls, overviews.count - 1)]
        overviewCalls += 1
        if throwsCancellation { throw CancellationError() }
        if holdOverview.isOn {
            await holdOverview.wait()
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    func run(accountIndex: Int?) async throws {
        runCalls.append(accountIndex)
        let failure = runFailure
        await holdRun.wait()
        if let failure { throw failure }
    }

    func stop() async throws {
        stopCalls += 1
        let failure = stopFailure
        await holdStop.wait()
        if let failure { throw failure }
    }

    func apply() async throws {
        applyCalls += 1
        let failure = applyFailure
        await holdApply.wait()
        if let failure { throw failure }
    }

    func createAccount(_ input: AccountInput) async throws -> Account {
        created.append(input)
        let result = createResult
        await holdCreate.wait()
        if cancelsWrites { throw CancellationError() }
        return try result.get()
    }

    func accountSecrets(index: Int) async throws -> AccountSecrets {
        secretsReads.append(index)
        let result = secretsResult
        if holdSecrets.isOn {
            await holdSecrets.wait()
            try Task.checkCancellation()
        }
        return try result.get()
    }

    func updateAccount(index: Int, _ input: AccountInput) async throws -> Account {
        updates.append(Update(index: index, input: input))
        let result = updateResult
        await holdUpdate.wait()
        if cancelsWrites { throw CancellationError() }
        return try result.get()
    }

    func deleteAccount(index: Int) async throws {
        deleted.append(index)
        let failure = deleteFailure
        await holdDelete.wait()
        if cancelsWrites { throw CancellationError() }
        if let failure { throw failure }
    }

    func logs() async throws -> [LogEntry] {
        logsCalls += 1
        let result = logsResult
        if logsThrowsCancellation { throw CancellationError() }
        await holdLogs.wait()
        return try result.get()
    }

    func saveSchedule(_ input: ScheduleInput) async throws -> Schedule {
        savedSchedules.append(input)
        let result = scheduleResult
        await holdSchedule.wait()
        if cancelsWrites { throw CancellationError() }
        return try result.get()
    }
}
