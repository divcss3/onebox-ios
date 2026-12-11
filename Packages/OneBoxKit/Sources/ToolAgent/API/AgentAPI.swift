import Foundation
import OneBoxCore

// Agent 页的接口按用处拆成几个小协议：一个视图模型只依赖它用到的那一个，测试里的假接口也只要实现那几个方法。
// 读取都由页面就地说明失败、不弹提示；发消息、停止、改名、删除失败时服务器的原话（「没连上 Codex 服务」「上一条还没回复完」）
// 就是最好的提示，交给调用方用 `describeError` 说出来。任何测试都不会向真实的 Codex 发消息。

/// AgentStatusAPI 是 Codex 服务状态的读取。
public protocol AgentStatusAPI: Sendable {
    func status() async throws -> AgentStatus
}

/// AgentAccountAPI 是两家服务商账户情况的读取。查不到时也是 200，原因在 `state` 与 `message` 里。
public protocol AgentAccountAPI: Sendable {
    /// balance 读 DeepSeek 账户余额。
    func balance() async throws -> AgentBalance
    /// quota 读 OpenRouter 免费模型今天的剩余请求次数。
    func quota() async throws -> AgentQuota
}

/// AgentThreadsAPI 是会话列表与对它的增删改。
public protocol AgentThreadsAPI: Sendable {
    /// threads 读会话列表，从新到旧；`before` 是上一页给的 `nextCursor`。
    func threads(before: String?) async throws -> AgentThreadList
    /// rename 给会话改名，回的是改名后的会话。
    func rename(id: String, title: String) async throws -> AgentThread
    /// remove 删除会话。
    func remove(id: String) async throws
    /// createThread 新建会话并发出第一条消息；`provider` 是它从头到尾用的服务商。
    /// `allowWrite` 每条消息都要明说：为假时服务器让 Codex 在只读沙箱里跑这个回合。
    func createThread(text: String, provider: AgentProvider, allowWrite: Bool) async throws -> AgentCreatedThread
}

/// AgentSessionAPI 是一个会话里的读与写。
public protocol AgentSessionAPI: Sendable {
    /// thread 打开一个会话：最近的回合、正在进行的事件，以及接事件流的位置。
    func thread(id: String) async throws -> AgentSnapshot
    /// turns 读更早的回合；`cursor` 是上一页给的 `nextCursor`。
    func turns(id: String, cursor: String) async throws -> AgentTurnsPage
    /// startTurn 在已有的会话里发一条消息；`allowWrite` 的含义同 `createThread`。
    func startTurn(id: String, text: String, allowWrite: Bool) async throws -> AgentStartedTurn
    /// interrupt 停止正在进行的回合。
    func interrupt(id: String) async throws
}

/// AgentStreamItem 是会话的事件流上依次送来的东西：连上了，或一条事件。
/// 「连上了」也走同一条序列而不是另给一个回调，这样它与事件的先后由序列保证，读的一方在一个循环里按序处理。
public enum AgentStreamItem: Sendable, Equatable {
    case opened
    case event(AgentStreamEvent)
}

/// AgentEventsAPI 是会话的事件流（SSE）。
public protocol AgentEventsAPI: Sendable {
    /// events 接一个会话的事件流：`epoch` 与 `after` 来自快照，服务器据此从断开的地方接着发。
    /// 服务器关掉流时序列正常结束；断线、太久没有动静、服务器回了错误时以 `ApiError` 结束。读的一方不再读，连接随之放弃。
    func events(id: String, epoch: String, after: Int) -> AsyncThrowingStream<AgentStreamItem, any Error>
}

/// LiveAgentAPI 走 `APIClient` 调后端。
public struct LiveAgentAPI: AgentStatusAPI, AgentAccountAPI, AgentThreadsAPI, AgentSessionAPI, AgentEventsAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func status() async throws -> AgentStatus {
        try await client.get("/agent/status")
    }

    public func balance() async throws -> AgentBalance {
        try await client.get("/agent/balance")
    }

    public func quota() async throws -> AgentQuota {
        try await client.get("/agent/quota")
    }

    public func threads(before: String?) async throws -> AgentThreadList {
        // 游标里有 `|` 与 `:`，查询参数的编码由 `APIClient` 统一做（只放过未保留字符）。
        let query = before.map { [URLQueryItem(name: "before", value: $0)] } ?? []
        return try await client.get("/agent/threads", query: query)
    }

    public func rename(id: String, title: String) async throws -> AgentThread {
        try await client.put(Self.path(id), body: try .json(AgentRenameRequest(title: title)))
    }

    public func remove(id: String) async throws {
        try await client.delete(Self.path(id))
    }

    public func createThread(text: String, provider: AgentProvider, allowWrite: Bool) async throws -> AgentCreatedThread
    {
        try await client.post(
            "/agent/threads",
            body: try .json(AgentCreateRequest(text: text, provider: provider, allowWrite: allowWrite)))
    }

    public func thread(id: String) async throws -> AgentSnapshot {
        try await client.get(Self.path(id))
    }

    public func turns(id: String, cursor: String) async throws -> AgentTurnsPage {
        try await client.get(Self.path(id) + "/turns", query: [URLQueryItem(name: "cursor", value: cursor)])
    }

    public func startTurn(id: String, text: String, allowWrite: Bool) async throws -> AgentStartedTurn {
        try await client.post(
            Self.path(id) + "/turns", body: try .json(AgentTurnRequest(text: text, allowWrite: allowWrite)))
    }

    public func interrupt(id: String) async throws {
        try await client.post(Self.path(id) + "/interrupt")
    }

    public func events(id: String, epoch: String, after: Int) -> AsyncThrowingStream<AgentStreamItem, any Error> {
        let query = [URLQueryItem(name: "epoch", value: epoch), URLQueryItem(name: "after", value: String(after))]
        let path = Self.path(id) + "/events"
        let client = client
        return AsyncThrowingStream { continuation in
            let events = client.events(
                path, query: query, as: AgentStreamEvent.self, onOpen: { continuation.yield(.opened) })
            let task = Task {
                do {
                    for try await event in events { continuation.yield(.event(event)) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// path 是一个会话的接口路径；会话号来自服务器，仍按不可信的文本编码。
    static func path(_ id: String) -> String {
        "/agent/threads/" + URLEncoding.encode(id)
    }
}

struct AgentCreateRequest: Encodable {
    let text: String
    let provider: AgentProvider
    let allowWrite: Bool

    enum CodingKeys: String, CodingKey {
        case text
        case provider
        case allowWrite = "allow_write"
    }
}

struct AgentTurnRequest: Encodable {
    let text: String
    let allowWrite: Bool

    enum CodingKeys: String, CodingKey {
        case text
        case allowWrite = "allow_write"
    }
}

struct AgentRenameRequest: Encodable {
    let title: String

    enum CodingKeys: String, CodingKey {
        case title
    }
}
