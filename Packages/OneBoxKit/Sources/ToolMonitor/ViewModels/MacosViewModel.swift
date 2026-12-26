import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// MacosViewModel 管 Windows 主机上 macOS 虚拟机的启动与关机：同一刻只发一个；被服务器拒绝的原因
/// （Windows 不在线、队列里还有待领命令）由 `ToolContext.perform` 原样弹出，收下了才提示已发出。
/// 行为逐条对齐 Web 的 `MacosManager.vue`。
@MainActor @Observable
public final class MacosViewModel {
    /// sending 是正在发的那一项；没有在发时是 nil。按钮据此转圈、禁用。
    public private(set) var sending: WindowsMacosAction?
    /// pending 是选中的动作，等在系统弹窗里确认。
    public private(set) var pending: WindowsMacosAction?

    private let api: any WindowsMacosAPI
    private let context: ToolContext

    public init(api: any WindowsMacosAPI, context: ToolContext) {
        self.api = api
        self.context = context
    }

    /// choose 记下要确认的动作；正在发请求时忽略。
    public func choose(_ action: WindowsMacosAction) {
        guard sending == nil else { return }
        pending = action
    }

    public func cancelPending() {
        pending = nil
    }

    /// confirm 在弹窗里确认后发出请求；返回是否成功，界面据此决定是否收起弹层。
    @discardableResult
    public func confirm(_ action: WindowsMacosAction) async -> Bool {
        pending = nil
        return await request(action)
    }

    /// request 递出一个请求。已经有一个在路上时什么也不做；返回是否被服务器收下。
    @discardableResult
    public func request(_ action: WindowsMacosAction) async -> Bool {
        guard sending == nil else { return false }
        sending = action
        defer { sending = nil }
        guard await context.perform({ try await self.api.windowsMacos(action) }) != nil else { return false }
        context.toasts.success(MacosPresentation.sent(action))
        return true
    }
}
