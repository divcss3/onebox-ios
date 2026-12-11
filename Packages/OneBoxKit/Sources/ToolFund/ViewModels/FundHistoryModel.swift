import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// FundHistoryModel 管「收益」卡的数据：组合的历史曲线（`GET /api/fund/history`）。
/// 它不自己轮询：持仓页每读一次列表就连同它一起读（见 `FundsViewModel.load()`），行为对齐 Web 的 `useFundPage.ts`：
/// 并发读取时只认最后发出的那一个，读失败而手里已经有数据就留着旧的。
@MainActor @Observable
public final class FundHistoryModel {
    /// state 是读取状态；有数据之后刷新失败不会回到失败态。
    public private(set) var state: LoadState<FundHistory> = .loading
    /// refreshFailed 为真表示手里是旧数据：最近一次刷新没成。
    public private(set) var refreshFailed = false

    private let api: any FundHistoryAPI
    private let gate = LatestGate()

    public init(api: any FundHistoryAPI) {
        self.api = api
    }

    /// history 是读到的曲线；还没读到、或第一次就失败时是 nil。
    public var history: FundHistory? { state.value }

    /// load 读一次。取消不是失败（离开页面时请求会以各种错误收场）；晚于更新的一次发出的读取，结果直接丢掉。
    func load() async {
        let ticket = gate.begin()
        // 失败态下重读，先回到「正在加载…」，免得失败提示一直挂着；已有数据的保持原样，在后台刷新。
        state.restart()
        let result: Result<FundHistory, any Error>
        do {
            result = .success(try await api.history())
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            result = .failure(error)
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        let failed = state.finish(result)
        if refreshFailed != failed { refreshFailed = failed }
    }
}
