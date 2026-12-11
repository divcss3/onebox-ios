import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// BackupViewModel 管备份页的读取、轮询与三个操作，行为逐条对齐 Web 的 `BackupView.vue`。
@MainActor @Observable
public final class BackupViewModel {
    /// Action 是页面上正在等服务器回应的操作；期间三个按钮都不可点。
    public enum Action: Sendable, Equatable { case run, connect, disconnect }

    /// busyInterval 与 idleInterval 是两种轮询节奏：备份在跑、或在等管理员去 Google 输入授权码时刷得勤一些，平时半分钟一次就够。
    static let busyInterval: Duration = .seconds(3)
    static let idleInterval: Duration = .seconds(30)

    public private(set) var listState: LoadState<BackupStatus> = .loading
    /// refreshFailed 为真说明这一轮刷新失败了、页面上是上一次读到的旧内容（第一次就失败走 `listState` 的失败态）。
    public private(set) var refreshFailed = false
    public private(set) var busy: Action?

    private let context: ToolContext
    private let api: any BackupAPI
    private let pasteboard: any PasteboardWriting
    private let clock: any Clock<Duration>
    /// gate 让每次取数领一张票，只采用最新一次的结果：操作之后立刻重取，操作之前发出的那次慢响应不能把页面改回旧状态。
    private let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        context: ToolContext, api: (any BackupAPI)? = nil, pasteboard: any PasteboardWriting = SystemPasteboard(),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.context = context
        self.api = api ?? LiveBackupAPI(client: context.api)
        self.pasteboard = pasteboard
        self.clock = clock
    }

    public var status: BackupStatus? { listState.value }

    /// canRun：配齐了、没有备份在跑、也没有别的操作在等回应。
    public var canRun: Bool {
        guard let status else { return false }
        return status.ready && !status.running && busy == nil
    }

    /// pollingInterval 是此刻该用的轮询间隔。
    var pollingInterval: Duration {
        status?.needsFastPolling == true ? Self.busyInterval : Self.idleInterval
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后按 `pollingInterval`。页面出现时调；已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: pollingInterval, clock: clock) { [weak self] in
            await self?.fetchStatus()
        }
        polling = loop
        loop.start()
    }

    /// stop 页面离开时调：撤掉轮询并让还在路上的结果作废。
    public func stop() {
        polling?.stop()
        polling = nil
        gate.invalidate()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完：下拉刷新与「重试」都走它。
    /// 在轮询里读（并入已经在跑的那一次），好让下拉刷新被取消时不连带取消读取。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await fetchStatus()
        }
    }

    /// retry 是失败态里的「重试」：回到「正在加载…」再读。
    public func retry() async {
        listState.restart()
        await refresh()
    }

    // MARK: 读取

    /// fetchStatus 读一次状态并记进来。失败时保留上一次的数据并提示，不把整页换成错误条：网络抖一下是常有的事。
    func fetchStatus() async {
        let ticket = gate.begin()
        let result: Result<BackupStatus, any Error>
        do {
            result = .success(try await api.status())
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        // 被取消（离开页面）时请求会以各种错误收场，不能当成「刷新失败」。
        guard gate.isCurrent(ticket), !Task.isCancelled else { return }
        let previous = listState.value
        refreshFailed = listState.finish(result)
        if case .success(let next) = result {
            if previous?.authorization?.isPending == true, next.authorization == nil, next.setup.authorized {
                context.toasts.success(BackupMessages.connected)
            }
        }
        polling?.interval = pollingInterval
    }

    // MARK: 操作

    /// act 做一件会改动数据的事：已经有一件在做就不再发请求（同一刻连点两下只发一个）；失败由 `perform` 弹服务器的原话。
    private func act<Value>(_ action: Action, _ work: () async throws -> Value) async -> Value? {
        guard busy == nil else { return nil }
        busy = action
        defer { busy = nil }
        return await context.perform(work)
    }

    /// connect 向 Google 要设备码，授权码马上显示出来，不等下一次轮询。
    public func connect() async {
        guard let authorization = await act(.connect, { try await self.api.authorize() }) else { return }
        update { $0.authorization = authorization }
        await fetchStatus()
    }

    /// disconnect 断开 Google Drive：不管之前是连着还是令牌已失效。
    public func disconnect() async {
        guard await act(.disconnect, { try await self.api.disconnect() }) != nil else { return }
        context.toasts.success(BackupMessages.disconnected)
        await fetchStatus()
    }

    /// run 请求立即备份一次；成功后马上把页面改成「正在备份」，不等服务器再问一遍。
    public func run() async {
        guard await act(.run, { try await self.api.run() }) != nil else { return }
        context.toasts.success(BackupMessages.started)
        update {
            $0.running = true
            $0.nextRunAt = nil
        }
        await fetchStatus()
    }

    /// copyCode 把授权码放进剪贴板并提示；系统不让写时也要说一声。
    public func copyCode(_ code: String) {
        if Clipboard.copy(code, pasteboard: pasteboard) {
            context.toasts.success(BackupMessages.codeCopied)
        } else {
            context.toasts.error(Clipboard.refusedMessage)
        }
    }

    private func update(_ change: (inout BackupStatus) -> Void) {
        guard var current = listState.value else { return }
        change(&current)
        listState = .loaded(current)
        polling?.interval = pollingInterval
    }
}
