import OneBoxTestSupport
import Synchronization

/// RaceClock 是专门造「睡醒与被撤销前后脚」的时钟：`wakeFirst()` 只叫醒最早挂上的那一个睡眠，并且不让出执行权，
/// 所以测试能在被叫醒的任务真正往下跑之前先把它撤掉。`ManualClock.advance` 叫醒后立刻让出执行权，造不出这个先后。
/// 它的 `sleep` 不响应取消：被撤销的任务只会被 `wakeFirst()` 叫醒，这正是要测的那一种醒法。
final class RaceClock: Clock, Sendable {
    typealias Instant = ManualClock.Instant

    private let base = ManualClock()
    private let parked = Mutex<[CheckedContinuation<Void, Never>]>([])

    var now: Instant { base.now }
    var minimumResolution: Duration { .zero }

    /// parkedCount 是此刻还在睡的人数。
    var parkedCount: Int { parked.withLock { $0.count } }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        await withCheckedContinuation { continuation in
            parked.withLock { $0.append(continuation) }
        }
    }

    /// wakeFirst 叫醒最早挂上的睡眠，没有人在睡就什么也不做。
    func wakeFirst() {
        let first = parked.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        first?.resume()
    }
}
