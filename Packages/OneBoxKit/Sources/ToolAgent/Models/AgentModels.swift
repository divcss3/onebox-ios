import Foundation
import OneBoxCore

// 这些模型对应 Web 的 `modules/agent/types.ts` 与后端 `backend/internal/modules/agent` 的 JSON：键名逐个写在 `CodingKeys` 里，
// 后端会把空切片写成 `null`，所以数组一律「缺了或为 null 就是空」。

/// AgentThread 是列表里的一个会话（后端 `thread`）。消息内容不在这里，要另读快照。
public struct AgentThread: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var title: String
    public let createdAt: String
    public let updatedAt: String
    /// running 说明此刻有没有回合在跑。
    public var running: Bool

    public init(
        id: String, title: String, createdAt: String, updatedAt: String, running: Bool
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.running = running
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case running
    }
}

/// AgentStatus 是 `GET /api/agent/status`：Codex 服务此刻连不连得上。
public struct AgentStatus: Decodable, Sendable, Equatable {
    /// connected 为真：此刻能和 Codex 说话。
    public let connected: Bool
    /// installed 为假：服务器上还没装过 onebox-codex 服务。
    public let installed: Bool
    /// agent 是 Codex 报的版本串，没连上时为空。
    public let agent: String
    /// workdir 是管理员在系统管理里设的工作目录；空表示用 Codex 服务自己的。
    public let workdir: String

    public init(connected: Bool, installed: Bool, agent: String, workdir: String) {
        self.connected = connected
        self.installed = installed
        self.agent = agent
        self.workdir = workdir
    }

    enum CodingKeys: String, CodingKey {
        case connected
        case installed
        case agent
        case workdir
    }
}

/// AgentUsageTotals 是一段用量的合计：`input` 含缓存命中的部分。
public struct AgentUsageTotals: Codable, Sendable, Equatable {
    public let input: Int
    public let cached: Int
    public let output: Int

    public init(input: Int, cached: Int, output: Int) {
        self.input = input
        self.cached = cached
        self.output = output
    }

    enum CodingKeys: String, CodingKey {
        case input
        case cached
        case output
    }

    /// none 是还没有任何用量。
    public static let none = AgentUsageTotals(input: 0, cached: 0, output: 0)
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
