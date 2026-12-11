import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// LogsViewModel 管日志页的读取，行为对齐 Web 的 `LogPanel.vue`：只在用户点开之后才读（平时不给 Rewards 服务添负担），
/// 读失败写在页面里并带重试；读到的最新的排在最上面。
@MainActor @Observable
public final class LogsViewModel {
    /// state 是日志的读取状态：第一次读之前与读的时候是「正在加载」，成功后是倒过来的列表（可以是空的）。
    public private(set) var state: LoadState<[LogEntry]> = .loading
    /// refreshFailed 为真表示最近一次刷新失败、页面上的是更早读到的内容。
    public private(set) var refreshFailed = false
    /// isLoading 为真表示有一次读取在路上：「刷新」置灰，同一刻只发一个请求。
    public private(set) var isLoading = false

    private let api: any RewardsAPI
    private var started = false

    public init(api: any RewardsAPI) {
        self.api = api
    }

    /// start 是页面出现时的第一次读。只读一次：侧滑返回被取消又回来、页面再出现，都不重复发请求。
    public func start() async {
        guard !started else { return }
        started = true
        await load()
    }

    /// retry 是第一次读失败后的「重试」：先回到「正在加载…」再读。
    public func retry() async {
        state.restart()
        await load()
    }

    /// load 读一次最近的日志并记进来。已经有一次在路上就什么也不做。
    /// 请求放进独立的任务：下拉刷新松手时 SwiftUI 会取消自己的任务，读取不能跟着取消。
    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        await Task { await self.fetch() }.value
        isLoading = false
    }

    private func fetch() async {
        let result: Result<[LogEntry], any Error>
        do {
            // 接口按时间从旧到新给，页面倒过来：最新的在最上面。
            result = .success(try await api.logs().reversed())
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        refreshFailed = state.finish(result)
    }
}
