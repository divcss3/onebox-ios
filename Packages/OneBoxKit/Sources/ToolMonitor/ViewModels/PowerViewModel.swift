import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// PowerViewModel 管重启与关机的请求：同一刻只发一个；被服务器拒绝的原因（没装辅助服务、上一个请求还在处理）
/// 由 `ToolContext.perform` 原样弹出，收下了才提示「已发出」。行为逐条对齐 Web 的 `PowerButtons.vue`。
@MainActor @Observable
public final class PowerViewModel {
    /// sending 是正在发的那一项；没有在发时是 nil。按钮据此转圈、禁用。
    public private(set) var sending: PowerAction?

    private let api: any PowerAPI
    private let context: ToolContext

    public init(api: any PowerAPI, context: ToolContext) {
        self.api = api
        self.context = context
    }

    /// request 递出一个请求。已经有一个在路上时什么也不做：重启与关机都不是点错了能撤回的事，更不能同时发两个。
    public func request(_ action: PowerAction) async {
        guard sending == nil else { return }
        sending = action
        defer { sending = nil }
        guard await context.perform({ try await self.api.requestPower(action) }) != nil else { return }
        context.toasts.success(PowerPresentation.sent(action))
    }
}
