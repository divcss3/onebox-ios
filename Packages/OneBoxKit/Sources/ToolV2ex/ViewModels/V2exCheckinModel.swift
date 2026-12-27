import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// V2exCheckinModel 管每日签到的状态与手动补签，行为逐条对齐 Web 的 `V2exView.vue` 里签到那一段。
@MainActor @Observable
public final class V2exCheckinModel {
    public private(set) var status: CheckinStatus?
    public private(set) var busy = false

    let context: ToolContext
    let api: any V2exAPI
    @ObservationIgnored private var generation = 0

    public init(context: ToolContext, api: (any V2exAPI)? = nil) {
        self.context = context
        self.api = api ?? LiveV2exAPI(client: context.api)
    }

    /// canCheckin 为真时页面上有「签到」按钮：配置了 Cookie 且今天还没签。
    public var canCheckin: Bool {
        status?.configured == true && status?.checkedInToday == false
    }

    /// summary 是状态那一行的文字，与 Web 的 `checkinSummary` 一致。
    public var summary: String {
        guard let value = status else { return "" }
        if value.checkedInToday { return value.message.isEmpty ? V2exMessages.checkinDone : value.message }
        if value.state == .failed { return V2exMessages.checkinFailed }
        if !value.configured { return value.message }
        if !value.message.isEmpty { return value.message }
        return V2exMessages.checkinDefault
    }

    /// load 读一次签到状态。读不到不打扰浏览（与 Web 一样忽略失败）；迟到的旧读数不盖掉更新的状态。
    public func load() async {
        generation += 1
        let mine = generation
        let result: CheckinStatus?
        do {
            result = try await api.checkinStatus()
        } catch is CancellationError {
            return
        } catch {
            return
        }
        guard mine == generation, !Task.isCancelled, let result else { return }
        status = result
    }

    /// manualCheckin 立即尝试一次签到：同一刻只发一个请求；成功、已失败与未配置按 Web 的规则给提示。
    public func manualCheckin() async {
        guard !busy else { return }
        busy = true
        generation += 1
        defer { busy = false }
        guard let view = await context.perform({ try await self.api.checkin() }) else { return }
        status = view
        if view.checkedInToday {
            context.toasts.success(view.message)
        } else if view.state == .failed || view.state == .unconfigured {
            context.toasts.error(view.message)
        } else if !view.message.isEmpty {
            context.toasts.info(view.message)
        }
    }
}
