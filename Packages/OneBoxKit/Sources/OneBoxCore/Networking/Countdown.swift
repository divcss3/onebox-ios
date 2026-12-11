import Synchronization

/// Countdown 是一个期限已经定下的倒计时：期限在创建的那一刻按时钟算好，之后任何时候调 `wait` 都睡到同一个时刻。
/// 不在 `wait` 里才去算期限，是因为开始睡的那一刻取决于任务何时被调度；先定期限，计时就与调度快慢无关，也就可测。
struct Countdown: Sendable {
    let wait: @Sendable () async throws -> Void

    init(clock: any Clock<Duration>, after limit: Duration) {
        // 打开 `any Clock` 才能拿到它具体的 Instant 类型来算期限。
        func arm<C: Clock<Duration>>(_ clock: C) -> @Sendable () async throws -> Void {
            let deadline = clock.now.advanced(by: limit)
            return { try await clock.sleep(until: deadline, tolerance: nil) }
        }
        wait = arm(clock)
    }
}

/// IdleTimer 是「多久没动静」的计时器：每次 `restart()` 都从头数，数满了就调一次 `onExpire`。
/// 事件流用它判断断线：只要还有字节在来（心跳也算），连接就是活的。
final class IdleTimer: Sendable {
    private struct State {
        var task: Task<Void, Never>?
        var generation = 0
        var stopped = false
    }

    private let clock: any Clock<Duration>
    private let limit: Duration
    private let onExpire: @Sendable () -> Void
    private let state = Mutex(State())

    init(clock: any Clock<Duration>, limit: Duration, onExpire: @escaping @Sendable () -> Void) {
        self.clock = clock
        self.limit = limit
        self.onExpire = onExpire
    }

    /// restart 丢掉正在数的，从头开始数。
    func restart() {
        let countdown = Countdown(clock: clock, after: limit)
        state.withLock { state in
            guard !state.stopped else { return }
            state.generation += 1
            let generation = state.generation
            state.task?.cancel()
            state.task = Task { [self] in
                do { try await countdown.wait() } catch { return }
                expire(generation)
            }
        }
    }

    /// stop 停掉计时，之后不会再触发。
    func stop() {
        state.withLock { state in
            state.stopped = true
            state.task?.cancel()
            state.task = nil
        }
    }

    /// expire 只在「这一轮还是最新的、也没被停掉」时才触发：睡醒的一瞬间正好被 `restart` 抢先，这一轮就作废。
    private func expire(_ generation: Int) {
        let due = state.withLock { state -> Bool in
            guard !state.stopped, state.generation == generation else { return false }
            state.stopped = true
            state.task = nil
            return true
        }
        if due { onExpire() }
    }
}
