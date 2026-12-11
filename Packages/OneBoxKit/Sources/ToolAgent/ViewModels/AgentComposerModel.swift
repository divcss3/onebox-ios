import Foundation
import Observation

/// AgentComposerModel 是输入条的状态：草稿、「正在发」与「正在停」。逻辑对应 Web 的 `Composer.vue`。
///
/// 草稿放在这里而不是视图的 `@State` 里：切换会话、新建会话、发送失败时，写好的字都不该丢；只有服务器收下了才清空。
@MainActor @Observable
public final class AgentComposerModel {
    /// maxScalars 与服务器的上限一致：一条消息最多 20000 个字符（服务器按 Unicode 字符数，不按 UTF-16 长度，也不按字素）。
    public static let maxScalars = 20_000

    public var text = ""
    public private(set) var sending = false
    public private(set) var stopping = false

    public init() {}

    /// message 是此刻会发出去的消息：两端的空白去掉；什么都没有（或全是空白）就是 nil。
    public var message: String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// canSend 说明此刻发得了不：要有内容，上一条不在发，没有回合在跑，也没有暂时不能发的原因。
    public func canSend(running: Bool, blocked: String) -> Bool {
        message != nil && !sending && !running && blocked.isEmpty
    }

    /// clamp 把超过上限的部分截掉：贴进来一大段文字时，输入框先替服务器拦住。
    public func clamp() {
        var scalars = text.unicodeScalars
        guard scalars.count > Self.maxScalars else { return }
        scalars.removeLast(scalars.count - Self.maxScalars)
        text = String(scalars)
    }

    /// send 把草稿交给 `submit`：服务器收下了（返回 true）才清空草稿；失败了写好的字留着，原因 `submit` 已经弹成提示。
    /// 等回复的时候用户又改了内容，那是下一条，不清；同一刻再点一次也不会发第二遍。返回值说明有没有发出去。
    @discardableResult
    public func send(running: Bool, blocked: String, submit: @MainActor (String) async -> Bool) async -> Bool {
        guard canSend(running: running, blocked: blocked), let sent = message else { return false }
        sending = true
        defer { sending = false }
        guard await submit(sent) else { return false }
        if message == sent { text = "" }
        return true
    }

    /// halt 让正在跑的回合停下；上一次「停止」还没回来时再点不会发第二遍。
    public func halt(stop: @MainActor () async -> Void) async {
        guard !stopping else { return }
        stopping = true
        defer { stopping = false }
        await stop()
    }
}
