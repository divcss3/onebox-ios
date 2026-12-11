import Foundation
import OneBoxCore

// 会话的快照与事件流里的原始数据：Codex 的回合与条目是驼峰命名的动态结构，服务器原样转发、字段不全可信，
// 所以回合、条目与事件参数都留成 `JSONValue`，进界面之前由 `AgentReducer` 整理（对应 Web 的 `reducer.ts`）。

/// AgentStreamEvent 是事件流和快照里的一条 Codex 事件；`seq` 为 0 的是不进缓冲的提示（连接状态、重取）。
public struct AgentStreamEvent: Codable, Sendable, Equatable {
    public let seq: Int
    public let method: String
    public let params: JSONValue

    public init(seq: Int, method: String, params: JSONValue) {
        self.seq = seq
        self.method = method
        self.params = params
    }

    enum CodingKeys: String, CodingKey {
        case seq
        case method
        case params
    }
}

/// AgentLiveView 是快照里「正在进行的回合」的事件。
public struct AgentLiveView: Decodable, Sendable, Equatable {
    public let turnID: String
    /// partial 为真：这些事件不是从回合开头起的，要接在已持久化的回合后面，而不是替换它。
    public let partial: Bool
    public let events: [AgentStreamEvent]

    public init(turnID: String, partial: Bool, events: [AgentStreamEvent]) {
        self.turnID = turnID
        self.partial = partial
        self.events = events
    }

    enum CodingKeys: String, CodingKey {
        case turnID = "turn_id"
        case partial
        case events
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        turnID = try container.decode(String.self, forKey: .turnID)
        partial = try container.decode(Bool.self, forKey: .partial)
        events = try container.decodeIfPresent([AgentStreamEvent].self, forKey: .events) ?? []
    }
}

/// AgentSnapshot 是打开一个会话时读到的东西：最近的回合、正在进行的事件，以及接事件流的位置。
public struct AgentSnapshot: Decodable, Sendable, Equatable {
    public let thread: AgentThread
    /// turns 是从早到晚的最近一页（Codex 的原始回合）。
    public let turns: [JSONValue]
    /// nextCursor 非空时还有更早的回合。
    public let nextCursor: String
    public let running: Bool
    public let live: AgentLiveView?
    /// usage 是会话累计的用量，和这一页回合各自的；之后的变化由事件流里的 `agent/usage` 带来。
    public let usage: AgentUsage
    /// epoch 与 seq 是接事件流用的：服务器重启后 epoch 会变，旧位置就作废。
    public let epoch: String
    public let seq: Int

    public init(
        thread: AgentThread, turns: [JSONValue], nextCursor: String, running: Bool, live: AgentLiveView?,
        usage: AgentUsage, epoch: String, seq: Int
    ) {
        self.thread = thread
        self.turns = turns
        self.nextCursor = nextCursor
        self.running = running
        self.live = live
        self.usage = usage
        self.epoch = epoch
        self.seq = seq
    }

    enum CodingKeys: String, CodingKey {
        case thread
        case turns
        case nextCursor = "next_cursor"
        case running
        case live
        case usage
        case epoch
        case seq
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        thread = try container.decode(AgentThread.self, forKey: .thread)
        turns = try container.decodeIfPresent([JSONValue].self, forKey: .turns) ?? []
        nextCursor = try container.decode(String.self, forKey: .nextCursor)
        running = try container.decode(Bool.self, forKey: .running)
        live = try container.decodeIfPresent(AgentLiveView.self, forKey: .live)
        usage = try container.decode(AgentUsage.self, forKey: .usage)
        epoch = try container.decode(String.self, forKey: .epoch)
        seq = try container.decode(Int.self, forKey: .seq)
    }
}

/// AgentTurnsPage 是往回翻出来的更早的一页回合。
public struct AgentTurnsPage: Decodable, Sendable, Equatable {
    public let turns: [JSONValue]
    public let nextCursor: String
    public let usage: AgentUsage

    public init(turns: [JSONValue], nextCursor: String, usage: AgentUsage) {
        self.turns = turns
        self.nextCursor = nextCursor
        self.usage = usage
    }

    enum CodingKeys: String, CodingKey {
        case turns
        case nextCursor = "next_cursor"
        case usage
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        turns = try container.decodeIfPresent([JSONValue].self, forKey: .turns) ?? []
        nextCursor = try container.decode(String.self, forKey: .nextCursor)
        usage = try container.decode(AgentUsage.self, forKey: .usage)
    }
}
