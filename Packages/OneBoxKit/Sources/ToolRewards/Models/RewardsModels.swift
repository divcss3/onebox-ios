import Foundation

// 本文件是 `GET /api/rewards/overview` 的线上形状，字段与 Web `types.ts` 逐项一致；`CodingKeys` 都显式写出。
// 总览里的账号只有「有没有密码」这类布尔值，没有密码、两步验证密钥与代理密码：它们走单独的接口，见 `AccountSecrets`。

/// ServiceState 是 Rewards 服务的运行状态；后端把认不出的值都收敛成 `unknown`，这里再兜一层，免得服务日后多出一种状态就读不出整份总览。
public enum ServiceState: String, Sendable, Equatable {
    case idle, starting, running, stopping, unknown
}

extension ServiceState: Decodable {
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ServiceState(rawValue: raw) ?? .unknown
    }
}

/// Release 是脚本新版本的检测结果：每天 08:00 查 GitHub 的发布列表。
public struct Release: Decodable, Sendable, Equatable {
    public let latest: String
    public let url: String
    public let checkedAt: String
    public let error: String
    public let errorAt: String
    /// updateAvailable 在不知道运行中的版本、或还没检测过时是 nil。
    public let updateAvailable: Bool?

    enum CodingKeys: String, CodingKey {
        case latest, url, error
        case checkedAt = "checked_at"
        case errorAt = "error_at"
        case updateAvailable = "update_available"
    }
}

/// Service 是 Rewards 服务的健康状况。
public struct Service: Decodable, Sendable, Equatable {
    public let reachable: Bool
    public let version: String
    public let state: ServiceState
    public let uptimeSec: Int?
    public let shuttingDown: Bool
    /// error 是连不上或没配好时给管理员看的固定提示；正常时为空串。
    public let error: String

    enum CodingKeys: String, CodingKey {
        case reachable, version, state, error
        case uptimeSec = "uptime_sec"
        case shuttingDown = "shutting_down"
    }
}

/// Schedule 是定时运行：每天在北京时间 `startHour` 点到 `endHour` 点之间，每个账号各自随机挑一个时刻，单独开跑。
public struct Schedule: Decodable, Sendable, Equatable {
    public let enabled: Bool
    /// startHour 是 0 到 23。
    public let startHour: Int
    /// endHour 是 1 到 24，晚于开始；24 点就是午夜。
    public let endHour: Int
    /// nextAt 是今天还没开跑的账号里最早的开跑时刻（RFC 3339，北京时间）；都跑过了、时间段已过或计划关着时是空串。
    public let nextAt: String
    /// legacyCron 是容器自带的固定时刻 cron，它还开着时才有，否则是空串：它会另外再跑一次。
    public let legacyCron: String

    enum CodingKeys: String, CodingKey {
        case enabled
        case startHour = "start_hour"
        case endHour = "end_hour"
        case nextAt = "next_at"
        case legacyCron = "legacy_cron"
    }
}

/// RunSummary 是正在进行或刚结束的那一轮运行。
public struct RunSummary: Decodable, Sendable, Equatable {
    public let runID: String
    public let operation: String
    public let status: String
    public let startedAt: String
    public let endedAt: String
    public let finished: Bool
    public let accountsTotal: Int?
    public let accountsSeen: Int?
    public let collected: Int?
    public let currentAccount: String

    enum CodingKeys: String, CodingKey {
        case operation, status, finished, collected
        case runID = "run_id"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case accountsTotal = "accounts_total"
        case accountsSeen = "accounts_seen"
        case currentAccount = "current_account"
    }
}

/// TaskCategory 是任务的四种归类：没做完（含没能确认）、做完了、这个账号没有、脚本不会做。
public enum TaskCategory: String, Sendable, Equatable {
    case incomplete, completed, unavailable
    case notApplicable = "not_applicable"
}

extension TaskCategory: Decodable {
    /// 认不出的归类按「脚本不处理」收：它在页面上默认收起，不会假装成没做完或做完了。
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TaskCategory(rawValue: raw) ?? .notApplicable
    }
}

/// TaskItem 是账号最近一次运行里的一项任务。`label`、`message` 是脚本给的英文，页面认不出 `activity` 或 `reason` 时才拿来顶上。
public struct TaskItem: Decodable, Sendable, Equatable {
    public let activity: String
    public let label: String
    /// platform 是 `desktop`、`mobile`，空串表示不分平台。
    public let platform: String
    public let category: TaskCategory
    public let reason: String
    public let message: String
    /// title 是活动自带的标题（微软给的），没有是空串。
    public let title: String
    /// points 在脚本没能核实时是 nil，不是 0。
    public let points: Int?
}

/// TaskCounts 是各类任务的总数，可以比 `items` 里的多：列表有上限。
public struct TaskCounts: Decodable, Sendable, Equatable {
    public let incomplete: Int
    public let completed: Int
    public let unavailable: Int
    public let notApplicable: Int

    enum CodingKeys: String, CodingKey {
        case incomplete, completed, unavailable
        case notApplicable = "not_applicable"
    }
}

public struct AccountTasks: Decodable, Sendable, Equatable {
    public let counts: TaskCounts
    /// items 里没做完的排在最前。
    public let items: [TaskItem]
}

/// PunchCard 是打卡卡片的进度。
public struct PunchCard: Decodable, Sendable, Equatable {
    public let title: String
    public let doneSteps: Int?
    public let totalSteps: Int?
    public let lockedSteps: Int?
    public let pointsGained: Int?
    public let pointsAvailable: Int?
    public let complete: Bool

    enum CodingKeys: String, CodingKey {
        case title, complete
        case doneSteps = "done_steps"
        case totalSteps = "total_steps"
        case lockedSteps = "locked_steps"
        case pointsGained = "points_gained"
        case pointsAvailable = "points_available"
    }
}

public struct AccountStats: Decodable, Sendable, Equatable {
    public let balance: Int?
    /// level 是账号等级（`1`、`2`……），只用来解释手机搜索额度为什么读不到。
    public let level: String
    public let status: String
    public let lastRunAt: String
    public let lastCollected: Int?
    public let lastSuccess: Bool?
    public let lastError: String
    public let totalCollected: Int?
    public let runs: Int?
    /// tasks 在脚本没给最近一次运行的任务明细时是 nil。
    public let tasks: AccountTasks?
    public let punchCards: [PunchCard]

    enum CodingKeys: String, CodingKey {
        case balance, level, status, runs, tasks
        case lastRunAt = "last_run_at"
        case lastCollected = "last_collected"
        case lastSuccess = "last_success"
        case lastError = "last_error"
        case totalCollected = "total_collected"
        case punchCards = "punch_cards"
    }
}

public struct AccountProxy: Decodable, Sendable, Equatable {
    public let url: String
    public let port: Int
    public let username: String
    public let hasPassword: Bool
    public let http: Bool

    enum CodingKeys: String, CodingKey {
        case url, port, username, http
        case hasPassword = "has_password"
    }
}

public struct Account: Decodable, Sendable, Equatable, Identifiable {
    public let index: Int
    public let email: String
    public let hasPassword: Bool
    public let hasTotp: Bool
    public let recoveryEmail: String
    public let geoLocale: String
    public let langCode: String
    public let proxy: AccountProxy?
    public let saveFingerprintDesktop: Bool
    public let saveFingerprintMobile: Bool
    /// nextRunAt 是定时运行给这个账号挑的、今天还没开跑的时刻（RFC 3339，北京时间）；计划关着、今天跑过或错过时是空串。
    public let nextRunAt: String
    /// stats 来自 Rewards 服务；服务连不上或还没有数据时是 nil，账号配置照样显示。
    public var stats: AccountStats?

    public var id: Int { index }

    enum CodingKeys: String, CodingKey {
        case index, email, proxy, stats
        case hasPassword = "has_password"
        case hasTotp = "has_totp"
        case recoveryEmail = "recovery_email"
        case geoLocale = "geo_locale"
        case langCode = "lang_code"
        case saveFingerprintDesktop = "save_fingerprint_desktop"
        case saveFingerprintMobile = "save_fingerprint_mobile"
        case nextRunAt = "next_run_at"
    }
}

public struct HistoryAccount: Decodable, Sendable, Equatable {
    public let email: String
    public let status: String
    public let balance: Int?
    public let collected: Int?
    public let error: String
    /// incomplete 是这一轮里没做完（含没能确认）的任务数；脚本没给时是 nil，页面不当成 0。
    public let incomplete: Int?
}

public struct HistoryRun: Decodable, Sendable, Equatable, Identifiable {
    public let runID: String
    public let operation: String
    public let status: String
    public let startedAt: String
    public let endedAt: String
    public let collected: Int?
    public let accounts: [HistoryAccount]

    public var id: String { runID }

    enum CodingKeys: String, CodingKey {
        case operation, status, collected, accounts
        case runID = "run_id"
        case startedAt = "started_at"
        case endedAt = "ended_at"
    }
}

/// LogEntry 是脚本的一行日志。
public struct LogEntry: Decodable, Sendable, Equatable {
    public let id: Int?
    public let ts: String
    /// level 是 `debug`、`info`、`warn`、`error`。
    public let level: String
    public let user: String
    public let platform: String
    public let title: String
    public let message: String
}

/// LogsResponse 是 `GET /api/rewards/logs` 的回应；`logs` 按时间从旧到新排，页面倒过来看。
struct LogsResponse: Decodable, Sendable, Equatable {
    let logs: [LogEntry]

    enum CodingKeys: String, CodingKey {
        case logs
    }
}

/// Overview 是 `GET /api/rewards/overview` 的全部内容。
public struct Overview: Decodable, Sendable, Equatable {
    public let installed: Bool
    public let service: Service
    public let release: Release
    /// pendingApply 为真表示账号文件改了、服务还没重启：改完账号后页面先把它改成真，再去读一次真实状态。
    public var pendingApply: Bool
    public var schedule: Schedule?
    public let run: RunSummary?
    public var accounts: [Account]
    public let history: [HistoryRun]
    public let errors: [LogEntry]
    /// degraded 是这一次没能读到的几块数据的名字；非空时页面说一句「部分数据暂时取不到」。
    public let degraded: [String]

    enum CodingKeys: String, CodingKey {
        case installed, service, release, schedule, run, accounts, history, errors, degraded
        case pendingApply = "pending_apply"
    }
}
