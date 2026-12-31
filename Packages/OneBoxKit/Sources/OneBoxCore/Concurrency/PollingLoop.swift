import Foundation
import OSLog

/// PollingLoop 让一件事「隔一会儿做一次」，是 Web 端 `usePolling` 的对应物。
///
/// - 开始时立刻跑一次，此后每次**运行结束**后再等 `interval` 才跑下一次：不管服务器多慢，两次运行都不会重叠。
/// - `interval` 可以随时改：从改的那一刻起按新间隔重新数；正在跑的那次结束后自然用新间隔。
///   设成 `nil` 表示歇着：不再自动运行；从 `nil` 改回有值时立刻跑一次。开始时即使歇着也会跑一次，页面才有东西可显示。
/// - 页面不在前台时歇着：调用方在进入后台时调 `pause()`，回到前台时调 `resume()`（补上一次并重新数）。
///   系统自己不会通知它；`scenePhase` 的 `.inactive`（下拉通知中心之类的瞬间）不该算进后台。
///   `pause()` 会取消正在跑的那次：iOS 在后台会挂起网络任务，留在路上的请求回到前台时多半已经过了时限，
///   会白白弹一次「请求超时」；回到前台重新跑一次才是新的。
/// - `refresh()` 随时手动跑一次：已经有一次在跑就并入它，并从它结束时重新数下一次。
/// - 任务自己处理错误；漏出来的错误交给 `report`（默认写日志），轮询继续。取消不算错误。
/// - `stop()` 之后彻底停止，并取消正在跑的那次；任务要配合取消（遇到 `Task.isCancelled` 或可取消的等待就收场）。
///
/// 必须在主线程上用：状态由页面的 Store 持有，任务也在主线程上更新它。
@MainActor
public final class PollingLoop {
    private let clock: any Clock<Duration>
    private let work: @MainActor () async throws -> Void
    private let report: @MainActor (any Error) -> Void

    private var started = false
    private var stopped = false
    private var paused = false
    private var running: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    /// generation 给每个计时器编号：计时器睡醒的一瞬间正好被取消或换掉时，认出它已经作废。
    private var generation = 0
    /// runGeneration 给每次运行编号：被 pause / stop 取消的那次回来时认出自己已经作废，不再动 running 或计时器。
    private var runGeneration = 0

    /// interval 是两次运行之间的间隔，`nil` 表示歇着。
    public var interval: Duration? {
        didSet { if interval != oldValue { intervalChanged(from: oldValue) } }
    }

    public init(
        interval: Duration?,
        clock: any Clock<Duration> = ContinuousClock(),
        report: @escaping @MainActor (any Error) -> Void = PollingLoop.logFailure,
        work: @escaping @MainActor () async throws -> Void
    ) {
        self.interval = interval
        self.clock = clock
        self.report = report
        self.work = work
    }

    /// start 开始轮询：立刻跑一次。只有第一次调用有效，`stop()` 之后也不能再开始。
    public func start() {
        guard !started, !stopped else { return }
        started = true
        _ = startRun()
    }

    /// stop 彻底停止：撤掉计时器、取消正在跑的那次，之后的一切调用都不再有作用。
    public func stop() {
        guard !stopped else { return }
        stopped = true
        stopClock()
        cancelRun()
    }

    /// pause 进入后台：不再自动运行，并取消正在跑的那次（它的取消不算失败）。
    public func pause() {
        guard isAlive, !paused else { return }
        paused = true
        stopClock()
        cancelRun()
    }

    /// resume 回到前台：立刻重跑一次（歇着的时候不补），随后照常计时。
    public func resume() {
        guard isAlive, paused else { return }
        paused = false
        if interval != nil { _ = startRun() }
    }

    /// refresh 立即运行一次并等它结束；已经有一次在跑就并入它。
    public func refresh() async {
        guard let run = startRun() else { return }
        await run.value
    }

    // MARK: 内部

    private var isAlive: Bool { started && !stopped }

    /// startRun 保证有一次运行在进行：已有就交回它，没有就开一次。运行先登记、后开跑，所以紧接着的第二次调用一定并入它。
    private func startRun() -> Task<Void, Never>? {
        guard isAlive else { return nil }
        if let running { return running }
        runGeneration &+= 1
        let mine = runGeneration
        let run = Task { await execute(mine) }
        running = run
        return run
    }

    private func cancelRun() {
        runGeneration &+= 1
        running?.cancel()
        running = nil
    }

    private func execute(_ mine: Int) async {
        do {
            try await work()
        } catch is CancellationError {
            // 被取消不是失败。
        } catch {
            // 停止或暂停时取消的那次不再报错；其余错误照常报。
            if isAlive, mine == runGeneration { report(error) }
        }
        guard mine == runGeneration else { return }
        running = nil
        startClock()
    }

    private func startClock() {
        stopClock()
        guard isAlive, !paused, let wait = interval else { return }
        let mine = generation
        let countdown = Countdown(clock: clock, after: wait)
        timer = Task { [weak self] in
            do { try await countdown.wait() } catch { return }
            self?.timerFired(mine)
        }
    }

    private func stopClock() {
        timer?.cancel()
        timer = nil
        generation &+= 1
    }

    private func timerFired(_ fired: Int) {
        guard fired == generation else { return }
        timer = nil
        _ = startRun()
    }

    private func intervalChanged(from previous: Duration?) {
        guard isAlive else { return }
        if interval == nil {
            stopClock()
        } else if previous == nil, !paused {
            _ = startRun()
        } else if running == nil {
            startClock()
        }
    }

    private nonisolated static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "dev.onebox.app", category: "polling")

    /// logFailure 是默认的错误处理：只记错误的类型名，不记内容，因为错误里可能带用户的数据。
    public nonisolated static func logFailure(_ error: any Error) {
        logger.error("轮询的任务失败了：\(String(describing: type(of: error)), privacy: .public)")
    }
}
