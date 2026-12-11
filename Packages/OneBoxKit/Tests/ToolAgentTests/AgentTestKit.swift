import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolAgent

// 样例数据对应 `Fixtures/agent/` 里的夹具：一个连着的 Codex 服务、两家服务商都能用、几个会话。数字与名字都是编出来的。

func makeThread(
    id: String = "fixture-thread-1", title: String = "排查磁盘占用", provider: AgentProvider = .deepseek,
    running: Bool = false, updatedAt: String = "2026-12-09T03:30:00Z"
) -> AgentThread {
    AgentThread(
        id: id, title: title, createdAt: "2026-12-08T10:00:00Z", updatedAt: updatedAt, provider: provider,
        running: running)
}

func makeProviders(openRouterReady: Bool = true, model: String = "fixture/model-a:free") -> [AgentProviderInfo] {
    [
        AgentProviderInfo(id: .deepseek, name: "DeepSeek", ready: true, model: "", problem: ""),
        AgentProviderInfo(
            id: .openrouter, name: "OpenRouter", ready: openRouterReady, model: openRouterReady ? model : "",
            problem: openRouterReady ? "" : "还没有设置 OpenRouter 的 API Key"),
    ]
}

func makeStatus(
    connected: Bool = true, installed: Bool = true, workdir: String = "/srv/example-workdir", notes: [String] = [],
    providers: [AgentProviderInfo] = makeProviders()
) -> AgentStatus {
    AgentStatus(
        connected: connected, installed: installed, agent: connected ? "codex-fixture 1.0.0" : "", workdir: workdir,
        notes: notes, providers: providers)
}

func makeBalance(
    state: AgentBalance.State = .ok, available: Bool = true, currency: String = "CNY", total: String = "18.79",
    message: String = ""
) -> AgentBalance {
    AgentBalance(
        state: state, available: available, currency: currency, total: total, granted: "0.00", toppedUp: total,
        message: message, checkedAt: "2026-12-09T04:00:00Z")
}

func makeQuota(state: AgentQuota.State = .ok, remaining: Int = 37, limit: Int = 50, message: String = "") -> AgentQuota
{
    AgentQuota(state: state, remaining: remaining, limit: limit, message: message, checkedAt: "2026-12-09T04:00:00Z")
}

func makeApiError(_ status: Int = 500, _ message: String = "读取失败") -> ApiError {
    ApiError(status: status, message: message)
}

/// ThreadCall 记下假接口收到的一次增删改请求。
enum ThreadCall: Equatable {
    case rename(id: String, title: String)
    case remove(id: String)
    case create(text: String, provider: AgentProvider, allowWrite: Bool)
}

/// ScriptedAgentAPI 是按剧本回答的假接口：状态、账户读数、会话列表与对它的增删改；能停在半路，也能记下被问了几次。
/// 它不连任何服务器，更不会碰真实的 Codex。
@MainActor
final class ScriptedAgentAPI: AgentStatusAPI, AgentAccountAPI, AgentThreadsAPI {
    var statusAnswer: () -> Result<AgentStatus, ApiError> = { .success(makeStatus()) }
    var balanceAnswer: () -> Result<AgentBalance, ApiError> = { .success(makeBalance()) }
    var quotaAnswer: () -> Result<AgentQuota, ApiError> = { .success(makeQuota()) }
    /// threadsAnswer 按 `before`（第一页是 nil）回答一页会话。
    var threadsAnswer: (String?) -> Result<AgentThreadList, ApiError> = { _ in
        .success(AgentThreadList(threads: [makeThread()], nextCursor: ""))
    }
    var renameAnswer: (String, String) -> Result<AgentThread, ApiError> = { id, title in
        .success(makeThread(id: id, title: title))
    }
    var removeAnswer: (String) -> Result<Void, ApiError> = { _ in .success(()) }
    var createAnswer: () -> Result<AgentCreatedThread, ApiError> = {
        .success(
            AgentCreatedThread(thread: makeThread(id: "fixture-thread-new", title: "新的会话"), turnID: "fixture-turn-new"))
    }

    var throwsCancellation = false

    let statusHold = Hold()
    let balanceHold = Hold()
    let quotaHold = Hold()
    let threadsHold = Hold()
    let writeHold = Hold()
    /// first…Hold 只拦第一次读取：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstStatusHold = Hold()
    let firstBalanceHold = Hold()
    let firstQuotaHold = Hold()
    let firstThreadsHold = Hold()

    private(set) var statusCalls = 0
    private(set) var balanceCalls = 0
    private(set) var quotaCalls = 0
    /// threadCalls 是读会话列表收到的 `before`，按先后。
    private(set) var threadCalls: [String?] = []
    /// writes 是改名、删除、新建收到的请求，按先后。
    private(set) var writes: [ThreadCall] = []

    func status() async throws -> AgentStatus {
        statusCalls += 1
        let result = statusAnswer()
        if statusCalls == 1 { await firstStatusHold.wait() }
        await statusHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func balance() async throws -> AgentBalance {
        balanceCalls += 1
        let result = balanceAnswer()
        if balanceCalls == 1 { await firstBalanceHold.wait() }
        await balanceHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func quota() async throws -> AgentQuota {
        quotaCalls += 1
        let result = quotaAnswer()
        if quotaCalls == 1 { await firstQuotaHold.wait() }
        await quotaHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func threads(before: String?) async throws -> AgentThreadList {
        threadCalls.append(before)
        let result = threadsAnswer(before)
        if threadCalls.count == 1 { await firstThreadsHold.wait() }
        await threadsHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func rename(id: String, title: String) async throws -> AgentThread {
        writes.append(.rename(id: id, title: title))
        let result = renameAnswer(id, title)
        await writeHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func remove(id: String) async throws {
        writes.append(.remove(id: id))
        let result = removeAnswer(id)
        await writeHold.wait()
        if throwsCancellation { throw CancellationError() }
        try result.get()
    }

    func createThread(text: String, provider: AgentProvider, allowWrite: Bool) async throws -> AgentCreatedThread {
        writes.append(.create(text: text, provider: provider, allowWrite: allowWrite))
        let result = createAnswer()
        await writeHold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

/// threadPage 造一页会话。
func threadPage(_ threads: [AgentThread], next: String = "") -> AgentThreadList {
    AgentThreadList(threads: threads, nextCursor: next)
}

/// ThrowingThreadsAPI 只会抛一个指定的错误，用来验证不是 `ApiError` 的失败怎么说。
struct ThrowingThreadsAPI: AgentThreadsAPI {
    let error: any Error

    func threads(before: String?) async throws -> AgentThreadList { throw error }
    func rename(id: String, title: String) async throws -> AgentThread { throw error }
    func remove(id: String) async throws { throw error }
    func createThread(text: String, provider: AgentProvider, allowWrite: Bool) async throws -> AgentCreatedThread {
        throw error
    }
}
