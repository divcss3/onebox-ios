import Synchronization
import Testing

@testable import OneBoxTestSupport

@Suite("ManualClock")
struct ManualClockTests {
    @Test("睡眠一直挂着，直到推进越过期限才醒")
    func sleepsUntilTimeIsAdvancedPastTheDeadline() async {
        let clock = ManualClock()
        let sleeper = Task { try await clock.sleep(for: .seconds(10)) }
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(9))
        #expect(clock.sleeperCount == 1)

        await clock.advance(by: .seconds(1))
        #expect(await eventually { clock.sleeperCount == 0 })
        #expect((try? await sleeper.value) != nil)
    }

    @Test("按期限先后叫醒，不按挂上的先后")
    func wakesInDeadlineOrder() async {
        let clock = ManualClock()
        let order = Mutex<[Int]>([])
        let sleepers = [5, 3, 8].map { seconds in
            Task {
                try await clock.sleep(for: .seconds(seconds))
                order.withLock { $0.append(seconds) }
            }
        }
        #expect(await clock.waitForSleepers(3))

        await clock.advance(by: .seconds(8))

        #expect(await eventually { order.withLock { $0.count } == 3 })
        #expect(order.withLock { $0 } == [3, 5, 8])
        for sleeper in sleepers { _ = try? await sleeper.value }
    }

    @Test("now 跟着推进走")
    func nowFollowsAdvance() async {
        let clock = ManualClock()
        let start = clock.now

        await clock.advance(by: .seconds(90))

        #expect(start.duration(to: clock.now) == .seconds(90))
    }

    @Test("取消让睡眠立即以 CancellationError 结束，并且不再占着名额")
    func cancellationEndsTheSleep() async {
        let clock = ManualClock()
        let sleeper = Task { try await clock.sleep(for: .seconds(60)) }
        #expect(await clock.waitForSleepers(1))

        sleeper.cancel()

        let outcome = await sleeper.result
        #expect(throws: CancellationError.self) { try outcome.get() }
        #expect(clock.sleeperCount == 0)
    }

    @Test("任务早已被取消时，sleep 立即抛出而不是挂起")
    func aTaskCancelledInAdvanceNeverParks() async {
        let clock = ManualClock()
        let sleeper = Task {
            // 等到自己被取消，再去睡：覆盖「取消先于登记」那条路径。
            while !Task.isCancelled { await Task.yield() }
            try await clock.sleep(for: .seconds(60))
        }
        sleeper.cancel()

        let outcome = await sleeper.result
        #expect(throws: CancellationError.self) { try outcome.get() }
        #expect(clock.sleeperCount == 0)
    }

    @Test("期限不在未来时立即返回")
    func aDeadlineNotInTheFutureReturnsAtOnce() async throws {
        let clock = ManualClock()

        try await clock.sleep(for: .zero)

        #expect(clock.sleeperCount == 0)
    }

    @Test("睡醒后再睡，新的期限从醒来的那一刻算起")
    func aSleeperThatSleepsAgainCountsFromWhereItWoke() async {
        let clock = ManualClock()
        let rounds = Mutex(0)
        let loop = Task {
            for _ in 0..<3 {
                try await clock.sleep(for: .seconds(1))
                rounds.withLock { $0 += 1 }
            }
        }

        for expected in 1...3 {
            #expect(await clock.waitForSleepers(1))
            await clock.advance(by: .seconds(1))
            #expect(await eventually { rounds.withLock { $0 } == expected })
        }
        _ = try? await loop.value
    }
}
