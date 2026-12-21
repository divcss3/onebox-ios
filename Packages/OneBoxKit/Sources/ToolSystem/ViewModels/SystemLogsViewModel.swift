import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// SystemLogsViewModel 管「系统管理 → 日志」页：读本机白名单服务的日志，按服务、时间、行数、关键词与级别筛选，
/// 可手动刷新、可选自动刷新、复制当前显示的行。行为与 Web 的 `LogPanel.vue` 一致。
@MainActor @Observable
public final class SystemLogsViewModel {
    public private(set) var state: LoadState<SystemLogsPayload> = .loading
    /// refreshFailed 为真表示最近一次刷新失败、页面上的是更早读到的内容。
    public private(set) var refreshFailed = false
    public private(set) var isLoading = false
    public private(set) var unit: SystemLogsUnit = .onebox
    public private(set) var range: SystemLogsRange = .h1
    public private(set) var lines: Int = SystemLogs.defaultLines
    public private(set) var level: SystemLogsLevel = .all
    /// keyword 是输入框里的草稿；点刷新、下拉刷新或在键盘上提交时才真正作为查询条件。
    public var keyword = ""
    public private(set) var autoRefresh = false

    private let api: any SystemAPI
    private let toasts: ToastCenter
    private let pasteboard: any PasteboardWriting
    private let clock: any Clock<Duration>
    @ObservationIgnored private var appliedKeyword = ""
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        context: ToolContext, api: (any SystemAPI)? = nil, clock: any Clock<Duration> = ContinuousClock(),
        pasteboard: any PasteboardWriting = SystemPasteboard()
    ) {
        self.api = api ?? LiveSystemAPI(client: context.api)
        self.toasts = context.toasts
        self.clock = clock
        self.pasteboard = pasteboard
    }

    isolated deinit {
        polling?.stop()
    }

    public var entries: [SystemLogEntry] { state.value?.entries ?? [] }
    public var canCopy: Bool { !entries.isEmpty }

    /// start 开始这一页的读取：立刻读一次，自动刷新打开时随后每五秒读一次；多次出现同一页只有一个轮询。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(
            interval: autoRefresh ? SystemLogs.autoRefreshInterval : nil, clock: clock
        ) { [weak self] in
            await self?.load()
        }
        polling = loop
        loop.start()
    }

    public func stop() {
        polling?.stop()
        polling = nil
        generation += 1
        isLoading = false
    }

    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立即读一次并等它读完；关键词改过就先按新的关键词从第一页读，否则并入轮询里正在跑的那一次。
    public func refresh() async {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != appliedKeyword {
            appliedKeyword = trimmed
            await filterChanged()
            return
        }
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// retry 是第一次读失败后的「重试」：先回到「正在加载…」再读。
    public func retry() async {
        state.restart()
        refreshFailed = false
        await load()
    }

    public func select(unit next: SystemLogsUnit) async {
        guard next != unit else { return }
        unit = next
        await filterChanged()
    }

    public func select(range next: SystemLogsRange) async {
        guard next != range else { return }
        range = next
        await filterChanged()
    }

    public func select(lines next: Int) async {
        guard next != lines else { return }
        lines = next
        await filterChanged()
    }

    public func select(level next: SystemLogsLevel) async {
        guard next != level else { return }
        level = next
        await filterChanged()
    }

    public func setAutoRefresh(_ on: Bool) {
        guard on != autoRefresh else { return }
        autoRefresh = on
        polling?.interval = on ? SystemLogs.autoRefreshInterval : nil
    }

    public func copy() {
        guard canCopy else { return }
        let text = SystemLogsPresentation.copyText(entries)
        if Clipboard.copy(text, pasteboard: pasteboard) {
            toasts.success(SystemMessages.logsCopied)
        } else {
            toasts.error(Clipboard.refusedMessage)
        }
    }

    private func filterChanged() async {
        state = .loading
        refreshFailed = false
        await load()
    }

    private func load() async {
        generation += 1
        let mine = generation
        let query = SystemLogsQuery(
            unit: unit, range: range, lines: lines, keyword: appliedKeyword, level: level)
        isLoading = true
        let result: Result<SystemLogsPayload, any Error>
        do {
            result = .success(try await api.logs(query))
        } catch is CancellationError {
            if mine == generation { isLoading = false }
            return
        } catch {
            if Task.isCancelled {
                if mine == generation { isLoading = false }
                return
            }
            result = .failure(error)
        }
        guard mine == generation else { return }
        refreshFailed = state.finish(result)
        isLoading = false
    }
}
