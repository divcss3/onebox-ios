import Foundation
import OneBoxCore

// 这些模型对应 Web 的 `modules/agent/types.ts` 与后端 `backend/internal/modules/agent` 的 JSON：键名逐个写在 `CodingKeys` 里，
// 后端会把空切片写成 `null`，所以数组一律「缺了或为 null 就是空」。

/// AgentProvider 是会话用的模型服务商：DeepSeek 按 Token 记账，OpenRouter 不记。
/// 取值来自服务器，不认识的也原样留着（界面上只特别对待 OpenRouter），所以是带原始值的结构而不是枚举。
public struct AgentProvider: RawRepresentable, Hashable, Sendable, Codable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public static let deepseek = AgentProvider(rawValue: "deepseek")
    public static let openrouter = AgentProvider(rawValue: "openrouter")

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// AgentThread 是列表里的一个会话（后端 `thread`）。消息内容不在这里，要另读快照。
public struct AgentThread: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var title: String
    public let createdAt: String
    public let updatedAt: String
    /// provider 是会话用的服务商：新建时定下，之后不变（Codex 不允许中途换）。
    public let provider: AgentProvider
    /// running 说明此刻有没有回合在跑。
    public var running: Bool

    public init(
        id: String, title: String, createdAt: String, updatedAt: String, provider: AgentProvider, running: Bool
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.provider = provider
        self.running = running
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case provider
        case running
    }
}

/// AgentProviderInfo 说明一个服务商此刻能不能用（后端 `providerView`）。
public struct AgentProviderInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: AgentProvider
    public let name: String
    /// ready 为真：现在可以用它开会话、发消息。
    public let ready: Bool
    /// model 是此刻会用的模型；DeepSeek 的由 Codex 自己的配置决定，为空。
    public let model: String
    /// problem 是不能用的原因，写给管理员看。
    public let problem: String

    public init(id: AgentProvider, name: String, ready: Bool, model: String, problem: String) {
        self.id = id
        self.name = name
        self.ready = ready
        self.model = model
        self.problem = problem
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case ready
        case model
        case problem
    }
}

/// AgentStatus 是 `GET /api/agent/status`：Codex 服务此刻连不连得上，以及可选的服务商。
public struct AgentStatus: Decodable, Sendable, Equatable {
    /// connected 为真：此刻能和 Codex 说话。
    public let connected: Bool
    /// installed 为假：服务器上还没装过 onebox-codex 服务。
    public let installed: Bool
    /// agent 是 Codex 报的版本串，没连上时为空。
    public let agent: String
    /// workdir 是管理员在系统管理里设的工作目录；空表示用 Codex 服务自己的。
    public let workdir: String
    /// notes 是给管理员的提醒：费用设置填错了、节假日数据还没拿到。
    public let notes: [String]
    /// providers 是可选的模型服务商，DeepSeek 在前。
    public let providers: [AgentProviderInfo]

    public init(
        connected: Bool, installed: Bool, agent: String, workdir: String, notes: [String] = [],
        providers: [AgentProviderInfo]
    ) {
        self.connected = connected
        self.installed = installed
        self.agent = agent
        self.workdir = workdir
        self.notes = notes
        self.providers = providers
    }

    enum CodingKeys: String, CodingKey {
        case connected
        case installed
        case agent
        case workdir
        case notes
        case providers
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        connected = try container.decode(Bool.self, forKey: .connected)
        installed = try container.decode(Bool.self, forKey: .installed)
        agent = try container.decode(String.self, forKey: .agent)
        workdir = try container.decode(String.self, forKey: .workdir)
        notes = try container.decodeIfPresent([String].self, forKey: .notes) ?? []
        providers = try container.decodeIfPresent([AgentProviderInfo].self, forKey: .providers) ?? []
    }
}

/// AgentUsageTotals 是一段用量的合计：`input` 含缓存命中的部分，`cost` 是记账当时估算的金额（元）。
public struct AgentUsageTotals: Codable, Sendable, Equatable {
    public let input: Int
    public let cached: Int
    public let output: Int
    public let cost: Double

    public init(input: Int, cached: Int, output: Int, cost: Double) {
        self.input = input
        self.cached = cached
        self.output = output
        self.cost = cost
    }

    enum CodingKeys: String, CodingKey {
        case input
        case cached
        case output
        case cost
    }

    /// none 是还没有任何用量。
    public static let none = AgentUsageTotals(input: 0, cached: 0, output: 0, cost: 0)
}

/// AgentUsage 是会话累计的用量，和其中各个回合（按回合 id）各自的。
public struct AgentUsage: Decodable, Sendable, Equatable {
    public let thread: AgentUsageTotals
    public let turns: [String: AgentUsageTotals]

    public init(thread: AgentUsageTotals, turns: [String: AgentUsageTotals] = [:]) {
        self.thread = thread
        self.turns = turns
    }

    enum CodingKeys: String, CodingKey {
        case thread
        case turns
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        thread = try container.decode(AgentUsageTotals.self, forKey: .thread)
        turns = try container.decodeIfPresent([String: AgentUsageTotals].self, forKey: .turns) ?? [:]
    }

    /// none 是还没有任何用量的会话。
    public static let none = AgentUsage(thread: .none)
}

/// AgentBalance 是 DeepSeek 账户余额（`GET /api/agent/balance`）。查不到不是接口出错：`state` 说明是哪种情况，`message` 是给人看的原因。
public struct AgentBalance: Decodable, Sendable, Equatable {
    public enum State: String, Sendable {
        case ok
        case noKey = "no_key"
        case failed
    }

    public let state: State
    /// available 是 DeepSeek 报的账户是否可用；余额不足时为假。
    public let available: Bool
    public let currency: String
    /// total、granted、toppedUp 是总余额、赠送的、充值的：DeepSeek 的原样数字（字符串）。
    public let total: String
    public let granted: String
    public let toppedUp: String
    public let message: String
    public let checkedAt: String

    public init(
        state: State, available: Bool, currency: String, total: String, granted: String = "", toppedUp: String = "",
        message: String = "", checkedAt: String = ""
    ) {
        self.state = state
        self.available = available
        self.currency = currency
        self.total = total
        self.granted = granted
        self.toppedUp = toppedUp
        self.message = message
        self.checkedAt = checkedAt
    }

    enum CodingKeys: String, CodingKey {
        case state
        case available
        case currency
        case total
        case granted
        case toppedUp = "topped_up"
        case message
        case checkedAt = "checked_at"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // 不认识的状态当「读失败」：界面照样把 `message` 摆出来，不会因为多了一种状态整个读不出来。
        state = State(rawValue: try container.decode(String.self, forKey: .state)) ?? .failed
        available = try container.decode(Bool.self, forKey: .available)
        currency = try container.decode(String.self, forKey: .currency)
        total = try container.decode(String.self, forKey: .total)
        granted = try container.decode(String.self, forKey: .granted)
        toppedUp = try container.decode(String.self, forKey: .toppedUp)
        message = try container.decode(String.self, forKey: .message)
        checkedAt = try container.decode(String.self, forKey: .checkedAt)
    }
}

/// AgentQuota 是 OpenRouter 免费模型今天的剩余请求次数（`GET /api/agent/quota`）。查不到不是接口出错：
/// `state` 说明是哪种情况，`message` 是给人看的原因。`none` 是 Key 能用但 OpenRouter 没报次数，没有数字可摆。
public struct AgentQuota: Decodable, Sendable, Equatable {
    public enum State: String, Sendable {
        case ok
        case none
        case noKey = "no_key"
        case failed
    }

    public let state: State
    /// remaining 与 limit 是还能请求几次、一天一共几次；`state` 不是 `ok` 时都是 0。
    public let remaining: Int
    public let limit: Int
    public let message: String
    public let checkedAt: String

    public init(state: State, remaining: Int, limit: Int, message: String = "", checkedAt: String = "") {
        self.state = state
        self.remaining = remaining
        self.limit = limit
        self.message = message
        self.checkedAt = checkedAt
    }

    enum CodingKeys: String, CodingKey {
        case state
        case remaining
        case limit
        case message
        case checkedAt = "checked_at"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = State(rawValue: try container.decode(String.self, forKey: .state)) ?? .failed
        remaining = try container.decode(Int.self, forKey: .remaining)
        limit = try container.decode(Int.self, forKey: .limit)
        message = try container.decode(String.self, forKey: .message)
        checkedAt = try container.decode(String.self, forKey: .checkedAt)
    }
}

/// AgentThreadList 是 `GET /api/agent/threads` 的一页，从新到旧。
public struct AgentThreadList: Decodable, Sendable, Equatable {
    public let threads: [AgentThread]
    /// nextCursor 非空时还有更早的会话，原样放进下一次请求的 `before`。
    public let nextCursor: String

    public init(threads: [AgentThread], nextCursor: String) {
        self.threads = threads
        self.nextCursor = nextCursor
    }

    enum CodingKeys: String, CodingKey {
        case threads
        case nextCursor = "next_cursor"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        threads = try container.decodeIfPresent([AgentThread].self, forKey: .threads) ?? []
        nextCursor = try container.decode(String.self, forKey: .nextCursor)
    }
}

/// AgentCreatedThread 是新建会话的回应：会话已建好，第一个回合已经开始。
public struct AgentCreatedThread: Codable, Sendable, Equatable {
    public let thread: AgentThread
    public let turnID: String

    public init(thread: AgentThread, turnID: String) {
        self.thread = thread
        self.turnID = turnID
    }

    enum CodingKeys: String, CodingKey {
        case thread
        case turnID = "turn_id"
    }
}

/// AgentStartedTurn 是发一条消息的回应：新回合的编号。
public struct AgentStartedTurn: Codable, Sendable, Equatable {
    public let turnID: String

    public init(turnID: String) { self.turnID = turnID }

    enum CodingKeys: String, CodingKey {
        case turnID = "turn_id"
    }
}
