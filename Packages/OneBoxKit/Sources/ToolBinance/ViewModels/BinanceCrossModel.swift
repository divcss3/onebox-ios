import Foundation
import Observation
import OneBoxCore

/// BinanceCrossModel 管 K 线图下面的「订阅金叉死叉」开关：全平台只有一条订阅，同一时刻只订一个周期，订阅这个周期会取代原来的。
/// 开关只在订阅的那个周期的图下面是开的；图看着别的周期时，开关是关的，并说明现在订阅的是哪个。
/// 行为对齐 Web 的 `CrossAlert.vue`：先按点下去的样子显示，保存失败再退回去，开关不等一次网络往返才动。
@MainActor @Observable
public final class BinanceCrossModel {
    /// subscribed 是服务器那边订阅的周期，空串是没有订阅。nil 是还不知道：还没读到，或者读失败了，开关就不装作知道。
    public private(set) var subscribed: String?
    /// isBusy 为真时开关停用：读与存都在路上时连点，会让两次请求的先后和页面上的状态对不上。一开始是真，读完才放开。
    public private(set) var isBusy = true
    /// failure 是最近一次读或存失败的原因；空串是没有。
    public private(set) var failure = ""

    private let api: any BinanceCrossAPI
    private let gate = LatestGate()

    public init(api: any BinanceCrossAPI) {
        self.api = api
    }

    /// isOn 是 `interval` 这个周期的开关开着没有：订阅的正好是它。
    public func isOn(for interval: BinanceKlineInterval) -> Bool {
        subscribed == interval.rawValue
    }

    /// elsewhere 是订阅着别的周期时它的名字，用来说明开关改订的是什么；没订阅、或订的就是 `interval` 是 nil。
    /// 服务器认识的周期比页面能选的多，不认得的名字原样写出来。
    public func elsewhere(for interval: BinanceKlineInterval) -> String? {
        guard let subscribed, !subscribed.isEmpty, subscribed != interval.rawValue else { return nil }
        return BinanceKlineInterval.label(of: subscribed)
    }

    /// load 读现在订阅的周期，图每次展开时读一次（Web 每次展开都是新建的，上一次的说明不带过来）。
    /// 读失败只说一声，并回到「不知道」，开关仍可试着用。
    public func load() async {
        isBusy = true
        failure = ""
        let ticket = gate.begin()
        let result: Result<BinanceCrossSubscription, any Error>
        do {
            result = .success(try await api.cross())
        } catch {
            result = .failure(error)
        }
        // 被更新的操作取代了，它接管 `isBusy`；这次读的结果也不再采用。
        guard gate.isCurrent(ticket) else { return }
        isBusy = false
        // 收起图时页面里的任务被取消，请求会以各种错误收场，不是失败。
        if Task.isCancelled { return }
        switch result {
        case .success(let reply):
            subscribed = reply.interval
        case .failure(let error):
            subscribed = nil
            failure = describeError(error, fallback: BinanceMessages.crossReadFailed)
        }
    }

    /// save 改订 `target`（空串是取消）。已经有一次读或存在路上就什么也不做（返回 nil）。
    /// 订阅的样子在这个调用里就同步改好：开关的绑定要在点下去的同一刻读到新值，等一次任务调度，开关会先弹回去再动。
    /// 返回的任务在保存完成时结束，页面不必等它，测试等它。
    /// 保存失败就退回原来的样子，并说明原因；成功以服务器回的为准，它回什么就是订阅成了什么。
    @discardableResult
    public func save(_ target: String) -> Task<Void, Never>? {
        guard !isBusy else { return nil }
        let before = subscribed
        subscribed = target
        isBusy = true
        failure = ""
        let ticket = gate.begin()
        return Task { await finishSaving(target, before: before, ticket: ticket) }
    }

    private func finishSaving(_ target: String, before: String?, ticket: LatestGate.Ticket) async {
        let result: Result<BinanceCrossSubscription, any Error>
        do {
            result = .success(try await api.setCross(target))
        } catch {
            result = .failure(error)
        }
        guard gate.isCurrent(ticket) else { return }
        isBusy = false
        switch result {
        case .success(let reply):
            subscribed = reply.interval
        case .failure(let error):
            subscribed = before
            failure = describeError(error, fallback: BinanceMessages.crossSaveFailed)
        }
    }
}
