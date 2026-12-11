import Foundation

// 对话在界面上的形状：Codex 的回合与条目由 `AgentReducer` 整理成这些值类型，视图只认它们（对应 Web 的 `types.ts` 里的 `Turn` 与 `Item`）。
// 全是 `Equatable` 的值类型：没动的回合与条目相等，界面据此只重画变了的部分，这是 Web 里「没动的保持同一个对象」在 SwiftUI 里的做法。

/// AgentTurnStatus 是一个回合的状态；不认识的状态由整理时当作已结束，免得输入框永远锁着。
public enum AgentTurnStatus: String, Sendable, Equatable {
    case inProgress
    case completed
    case interrupted
    case failed
}

/// AgentStepStatus 是命令、改文件、工具调用这类步骤的状态。
/// `interrupted` 不是 Codex 报的：回合已经结束、步骤却还显示进行中时，由整理时补上，免得它一直「运行中」。
public enum AgentStepStatus: String, Sendable, Equatable {
    case inProgress
    case completed
    case failed
    case declined
    case interrupted
}

/// AgentTurn 是对话里的一个回合：用户的一次提问，加上 Codex 为它做的一切。
public struct AgentTurn: Sendable, Equatable, Identifiable {
    public let id: String
    public var status: AgentTurnStatus
    public var items: [AgentItem]
    /// error 是回合出错时服务器的原话。
    public var error: String?
    public var durationMs: Double?

    public init(
        id: String, status: AgentTurnStatus, items: [AgentItem] = [], error: String? = nil, durationMs: Double? = nil
    ) {
        self.id = id
        self.status = status
        self.items = items
        self.error = error
        self.durationMs = durationMs
    }
}

/// AgentReasoning 是模型的推理：`summary` 是摘要的各段，`content` 是原始推理的各段；两者按下标分段，下标来自服务器。
public struct AgentReasoning: Sendable, Equatable {
    public let id: String
    public var summary: [String]
    public var content: [String]

    public init(id: String, summary: [String] = [], content: [String] = []) {
        self.id = id
        self.summary = summary
        self.content = content
    }
}

/// AgentCommand 是 Codex 跑的一条命令。
public struct AgentCommand: Sendable, Equatable {
    public let id: String
    public var command: String
    public var cwd: String
    public var status: AgentStepStatus
    /// output 是命令的输出，太长时只留末尾（报错和结论通常在最后）。
    public var output: String
    /// truncated 说明输出被截过：这里留的不是全部。
    public var truncated: Bool
    public var exitCode: Double?
    public var durationMs: Double?

    public init(
        id: String, command: String = "", cwd: String = "", status: AgentStepStatus = .inProgress, output: String = "",
        truncated: Bool = false, exitCode: Double? = nil, durationMs: Double? = nil
    ) {
        self.id = id
        self.command = command
        self.cwd = cwd
        self.status = status
        self.output = output
        self.truncated = truncated
        self.exitCode = exitCode
        self.durationMs = durationMs
    }
}

/// AgentFileEdit 是一个文件上的一处改动。
public struct AgentFileEdit: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        case add
        case update
        case delete
    }

    public let path: String
    public let kind: Kind
    /// movePath 是改动同时把文件挪到了哪里；没挪就是 nil。
    public let movePath: String?
    /// diff 是统一差异格式的文本。
    public let diff: String

    public init(path: String, kind: Kind, movePath: String? = nil, diff: String) {
        self.path = path
        self.kind = kind
        self.movePath = movePath
        self.diff = diff
    }
}

/// AgentFileChange 是 Codex 一次改文件的动作，里面可以有好几处改动。
public struct AgentFileChange: Sendable, Equatable {
    public let id: String
    public var status: AgentStepStatus
    public var changes: [AgentFileEdit]

    public init(id: String, status: AgentStepStatus, changes: [AgentFileEdit]) {
        self.id = id
        self.status = status
        self.changes = changes
    }
}

/// AgentToolCall 是 Codex 调用的一个工具（MCP 或动态工具）。
public struct AgentToolCall: Sendable, Equatable {
    public let id: String
    /// name 是工具名；MCP 的写成「服务/工具」。
    public let name: String
    public var status: AgentStepStatus
    public let error: String?

    public init(id: String, name: String, status: AgentStepStatus, error: String? = nil) {
        self.id = id
        self.name = name
        self.status = status
        self.error = error
    }
}

/// AgentItem 是回合里的一个条目。
public enum AgentItem: Sendable, Equatable, Identifiable {
    case userMessage(id: String, text: String)
    case agentMessage(id: String, text: String)
    case reasoning(AgentReasoning)
    case plan(id: String, text: String)
    case command(AgentCommand)
    case fileChange(AgentFileChange)
    case toolCall(AgentToolCall)
    case webSearch(id: String, query: String)
    /// notice 是一句提示：整理了对话上下文，或一种没见过的条目（只写出它的类型）。
    case notice(id: String, text: String)

    public var id: String {
        switch self {
        case .userMessage(let id, _), .agentMessage(let id, _), .plan(let id, _), .webSearch(let id, _),
            .notice(let id, _):
            id
        case .reasoning(let item): item.id
        case .command(let item): item.id
        case .fileChange(let item): item.id
        case .toolCall(let item): item.id
        }
    }
}
