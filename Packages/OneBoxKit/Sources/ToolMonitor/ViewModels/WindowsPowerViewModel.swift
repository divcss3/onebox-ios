import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// WindowsPowerViewModel 管 Windows 的唤醒、重启与关机：同一刻只发一个；被服务器拒绝的原因
/// （不在线、没有 MAC、上一个请求还在等待）由 `ToolContext.perform` 原样弹出，收下了才提示已发出。
/// 行为逐条对齐 Web 的 `WindowsPowerButton.vue`。
@MainActor @Observable
public final class WindowsPowerViewModel {
    /// sending 是正在发的那一项；没有在发时是 nil。按钮据此转圈、禁用。
    public private(set) var sending: WindowsPowerAction?
    /// pending 是选中的动作，等在系统弹窗里确认。
    public private(set) var pending: WindowsPowerAction?

    private let api: any WindowsPowerAPI
    private let context: ToolContext

    public init(api: any WindowsPowerAPI, context: ToolContext) {
        self.api = api
        self.context = context
    }

    /// choose 记下要确认的动作；正在发请求时忽略。
    public func choose(_ action: WindowsPowerAction) {
        guard sending == nil else { return }
        pending = action
    }

    public func cancelPending() {
        pending = nil
    }

    /// confirm 在弹窗里确认后发出请求；返回是否成功，界面据此决定是否收起弹层。
    /// 动作由弹窗带来、不从 `pending` 里读：点按钮时系统会先把 `pending` 清掉。
    @discardableResult
    public func confirm(_ action: WindowsPowerAction) async -> Bool {
        pending = nil
        return await request(action)
    }

    /// request 递出一个请求。已经有一个在路上时什么也不做；返回是否被服务器收下。
    @discardableResult
    public func request(_ action: WindowsPowerAction) async -> Bool {
        guard sending == nil else { return false }
        sending = action
        defer { sending = nil }
        guard await context.perform({ try await self.api.windowsPower(action) }) != nil else { return false }
        context.toasts.success(WindowsPowerPresentation.sent(action))
        return true
    }
}
