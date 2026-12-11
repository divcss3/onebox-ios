import Synchronization

/// ManualClock 是只由测试推进的时钟：`sleep` 的人一直睡到测试 `advance` 越过他的期限，真实时间不参与。
/// 用它代替真睡，让超时、退避、轮询这类「过了多久」的行为在毫秒内确定地测完。
public final class ManualClock: Clock, Sendable {
    public struct Instant: InstantProtocol {
        public var offset: Duration

        public func advanced(by duration: Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        public func duration(to other: Instant) -> Duration {
            other.offset - offset
        }

        public static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private struct Sleeper {
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var nextID = 0
        var startedSleeps = 0
        var sleepers: [Int: Sleeper] = [:]
        /// cancelledBeforeParking 记下「取消先于登记」的睡眠：取消回调与登记在不同线程，谁先到不确定。
        var cancelledBeforeParking: Set<Int> = []
    }

    private let state = Mutex(State())

    public init() {}

    public var now: Instant { state.withLock { $0.now } }

    public var minimumResolution: Duration { .zero }

    /// sleeperCount 是此刻还在睡的人数：测试用它确认「计时器已经挂上」或「没有遗留的计时器」。
    public var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    /// startedSleeps 是 `sleep` 被调用过的总次数，不论睡没睡成、睡到没有。
    /// 测试靠它知道「计时器被重新挂上了」，也就是上一块数据已经被读走：此刻的睡眠人数分不清这一点。
    public var startedSleeps: Int { state.withLock { $0.startedSleeps } }

    public func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        let id = state.withLock { state -> Int in
            state.nextID += 1
            state.startedSleeps += 1
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                enum Action { case wake, cancel, park }
                let action = state.withLock { state -> Action in
                    if state.cancelledBeforeParking.remove(id) != nil { return .cancel }
                    if deadline <= state.now { return .wake }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return .park
                }
                switch action {
                case .wake: continuation.resume()
                case .cancel: continuation.resume(throwing: CancellationError())
                case .park: break
                }
            }
        } onCancel: {
            let parked = state.withLock { state -> Sleeper? in
                if let sleeper = state.sleepers.removeValue(forKey: id) { return sleeper }
                state.cancelledBeforeParking.insert(id)
                return nil
            }
            parked?.continuation.resume(throwing: CancellationError())
        }
    }

    /// advance 把时间往前推 `duration`，按期限先后叫醒途中到期的人。
    /// 每叫醒一个就让出执行权，好让他跑到下一个等待点；他可能又挂上一个新的计时器，这个新计时器也算在这次推进里。
    public func advance(by duration: Duration) async {
        let target = state.withLock { $0.now.advanced(by: duration) }
        while true {
            let due = state.withLock { state -> Sleeper? in
                let next = state.sleepers.filter { $0.value.deadline <= target }
                    .min { $0.value.deadline < $1.value.deadline }
                guard let next else {
                    state.now = target
                    return nil
                }
                state.now = max(state.now, next.value.deadline)
                state.sleepers.removeValue(forKey: next.key)
                return next.value
            }
            guard let due else { return }
            due.continuation.resume()
            await Self.letOthersRun()
        }
    }

    /// waitForSleepers 等到至少有 `count` 个人在睡，返回是否等到；超时返回 false，不让测试无限挂着。
    public func waitForSleepers(_ count: Int = 1, timeout: Duration = .seconds(5)) async -> Bool {
        await eventually(timeout: timeout) { sleeperCount >= count }
    }

    /// letOthersRun 让被叫醒的任务有机会往下跑：他们在别的线程上，只让出一次不够。
    private static func letOthersRun() async {
        for _ in 0..<5 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(1))
    }
}
