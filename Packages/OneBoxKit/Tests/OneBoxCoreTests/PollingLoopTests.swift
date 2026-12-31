import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxCore

private enum ProbeError: Error { case boom }

/// PollProbe 是被轮询的「任务」：数它开始、收场了几次，并能让它卡住、失败。
@MainActor
private final class PollProbe {
    /// gated 为真时，每次运行都停在半路，直到测试 `release()`。
    var gated = false
    /// failures 是接下来要失败的次数。
    var failures = 0
    private(set) var started = 0
    /// finished 是已经收场的次数：正常完成、失败、被取消都算。
    private(set) var finished = 0
    private(set) var sawCancellation = false
    private let gate = AsyncStream<Void>.makeStream()

    func work() async throws {
        started += 1
        defer { finished += 1 }
        if failures > 0 {
            failures -= 1
            throw ProbeError.boom
        }
        if gated {
            for await _ in gate.stream { break }
            if Task.isCancelled {
                sawCancellation = true
                throw CancellationError()
            }
        }
    }

    func release() { gate.continuation.yield() }
}

/// PollHarness 把被测的循环、假时钟、被轮询的任务和收到的错误报告摆在一起。
@MainActor
private struct PollHarness {
    let clock = ManualClock()
    let probe = PollProbe()
    let reported = Collector<String>()
    let loop: PollingLoop

    init(interval: Duration? = .seconds(5)) {
        let probe = probe
        let reported = reported
        loop = PollingLoop(
            interval: interval, clock: clock,
            report: { reported.append(String(describing: $0)) },
            work: { try await probe.work() })
    }

    /// settled 等到第 `runs` 次运行收场；`clockArmed` 为真时还要等下一个计时器挂上。
    func settled(runs: Int, clockArmed: Bool = true) async -> Bool {
        guard await eventually({ probe.finished >= runs }) else { return false }
        return clockArmed ? await clock.waitForSleepers(1) : true
    }
}

private let interval = Duration.seconds(5)

@MainActor
@Suite("PollingLoop：节奏")
struct PollingLoopRhythmTests {
    @Test("开始就立刻跑一次，且只跑一次")
    func runsAtOnceWhenStarted() async {
        let h = PollHarness()
        defer { h.loop.stop() }

        h.loop.start()

        #expect(await eventually { h.probe.started == 1 })
    }

    @Test("start 只有第一次有效")
    func startingTwiceDoesNothingTheSecondTime() async {
        let h = PollHarness()
        defer { h.loop.stop() }

        h.loop.start()
        h.loop.start()
        #expect(await h.settled(runs: 1))

        #expect(h.probe.started == 1)
    }

    @Test("每次运行结束一个间隔之后再跑，差一毫秒都不跑")
    func runsAgainOneIntervalAfterEachRunFinishes() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))

        await h.clock.advance(by: interval - .milliseconds(1))
        #expect(h.probe.started == 1)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await h.settled(runs: 2))

        await h.clock.advance(by: interval)
        #expect(await h.settled(runs: 3))
    }

    @Test("慢的一次没结束就不会重叠，结束后再等一个间隔")
    func waitsForASlowRunInsteadOfOverlappingIt() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        await h.clock.advance(by: interval * 4)
        #expect(h.probe.started == 1)
        #expect(h.clock.sleeperCount == 0)

        h.probe.release()
        #expect(await h.settled(runs: 1))
        await h.clock.advance(by: interval)
        #expect(await eventually { h.probe.started == 2 })
    }

    @Test("手动刷新：并入正在跑的那次，下一次从它结束时数起")
    func refreshJoinsARunUnderWayAndCountsFromItsEnd() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        let first = Task { await h.loop.refresh() }
        let second = Task { await h.loop.refresh() }
        await Task.yield()
        #expect(h.probe.started == 1)

        h.probe.release()
        await first.value
        await second.value
        #expect(h.probe.started == 1)
        #expect(await h.clock.waitForSleepers(1))
        await h.clock.advance(by: interval - .milliseconds(1))
        #expect(h.probe.started == 1)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await eventually { h.probe.started == 2 })
    }

    @Test("提前手动刷新：现在就跑，下一次从这次结束重新数满一个间隔")
    func askingToRunEarlyRestartsTheWait() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))
        await h.clock.advance(by: interval - .seconds(1))

        await h.loop.refresh()
        #expect(h.probe.started == 2)
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: interval - .milliseconds(1))
        #expect(h.probe.started == 2)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await eventually { h.probe.started == 3 })
    }

    @Test("同一个间隔再赋一次，不重新计时")
    func assigningTheSameIntervalDoesNotRestartTheWait() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))
        await h.clock.advance(by: .seconds(2))
        let sleeps = h.clock.startedSleeps

        h.loop.interval = interval

        #expect(h.clock.startedSleeps == sleeps)
        await h.clock.advance(by: .seconds(3))
        #expect(await eventually { h.probe.started == 2 })
    }
}

@MainActor
@Suite("PollingLoop：前后台")
struct PollingLoopPhaseTests {
    @Test("在后台歇着，回到前台立刻补一次再照常计时")
    func restsInTheBackgroundAndCatchesUpOnReturn() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))

        h.loop.pause()
        #expect(h.clock.sleeperCount == 0)
        await h.clock.advance(by: interval * 6)
        #expect(h.probe.started == 1)

        h.loop.resume()
        #expect(await h.settled(runs: 2))
        await h.clock.advance(by: interval)
        #expect(await eventually { h.probe.started == 3 })
    }

    @Test("回到前台时旧的一次还在跑：取消它，回来立刻开始新的一次")
    func returningCancelsTheRunFromBeforeAndStartsAFreshOne() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        h.loop.pause()
        #expect(await eventually { h.probe.sawCancellation })
        #expect(h.reported.count == 0, "被取消不算失败")

        h.probe.gated = false
        h.loop.resume()
        #expect(await h.settled(runs: 2))
        #expect(h.probe.started == 2)

        #expect(h.clock.sleeperCount == 1)
        await h.clock.advance(by: interval)
        #expect(await eventually { h.probe.started == 3 })
    }

    @Test("暂停会取消在途的那次；后台不再计时，回到前台才重新跑")
    func pausingCancelsTheRunInProgressAndWaitsForReturn() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        h.loop.pause()
        #expect(await eventually { h.probe.sawCancellation })
        #expect(await eventually { h.probe.finished == 1 })
        #expect(h.reported.count == 0)
        await h.clock.advance(by: interval * 6)
        #expect(h.probe.started == 1)
        #expect(h.clock.sleeperCount == 0)

        h.probe.gated = false
        h.loop.resume()
        #expect(await h.settled(runs: 2))
        #expect(h.probe.started == 2)
    }

    @Test("重复进入后台没有任何效果")
    func pausingTwiceChangesNothing() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))
        h.loop.pause()

        h.loop.pause()
        await h.clock.advance(by: interval * 3)

        #expect(h.probe.started == 1)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("没进过后台就「回到前台」：什么也不做，不白白多跑一次")
    func resumingWithoutHavingPausedDoesNothing() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))

        h.loop.resume()
        await Task.yield()

        #expect(h.probe.started == 1)
    }
}

@MainActor
@Suite("PollingLoop：出错与停止")
struct PollingLoopStopTests {
    @Test("一次运行失败：记下错误，轮询照常继续")
    func keepsGoingAfterARunFailsAndReportsIt() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.failures = 1

        h.loop.start()

        #expect(await eventually { h.reported.count == 1 })
        #expect(h.reported.values.first == "boom")
        #expect(await h.clock.waitForSleepers(1))
        await h.clock.advance(by: interval)
        #expect(await eventually { h.probe.started == 2 })
        #expect(h.reported.count == 1)
    }

    @Test("停止：取消正在跑的那次，不算失败，之后什么调用都不再有作用")
    func stopsForGoodAndCallsOffTheRunUnderWay() async {
        let h = PollHarness()
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        h.loop.stop()

        #expect(await eventually { h.probe.sawCancellation })
        #expect(await eventually { h.probe.finished == 1 })
        await h.clock.advance(by: interval * 3)
        h.loop.pause()
        h.loop.resume()
        await h.loop.refresh()
        h.loop.interval = .seconds(1)
        await h.clock.advance(by: interval * 3)
        #expect(h.probe.started == 1)
        #expect(h.reported.count == 0)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("在两次运行之间停止：不留计时器")
    func leavesNoTimerBehindWhenStoppedBetweenRuns() async {
        let h = PollHarness()
        h.loop.start()
        #expect(await h.settled(runs: 1))
        #expect(h.clock.sleeperCount == 1)

        h.loop.stop()

        #expect(h.clock.sleeperCount == 0)
    }

    @Test("停止之后不能再开始")
    func cannotStartAfterStopping() async {
        let h = PollHarness()
        h.loop.stop()

        h.loop.start()
        await h.loop.refresh()

        #expect(h.probe.started == 0)
    }
}

@MainActor
@Suite("PollingLoop：可变的间隔")
struct PollingLoopIntervalTests {
    @Test("改间隔：从改的那一刻起按新长度重新数")
    func countsTheNewLengthFromTheMomentItChanges() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))
        await h.clock.advance(by: .seconds(2))
        let sleeps = h.clock.startedSleeps

        h.loop.interval = .seconds(1)
        #expect(await eventually { h.clock.startedSleeps > sleeps })
        await h.clock.advance(by: .milliseconds(999))
        #expect(h.probe.started == 1)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await h.settled(runs: 2))

        await h.clock.advance(by: .seconds(1))
        #expect(await eventually { h.probe.started == 3 })
    }

    @Test("改间隔时正好有一次在跑：它结束后用新长度")
    func usesTheNewLengthAfterARunThatWasUnderWayWhenItChanged() async {
        let h = PollHarness()
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        h.loop.interval = .seconds(1)
        await h.clock.advance(by: .seconds(10))
        #expect(h.probe.started == 1)

        h.probe.release()
        #expect(await h.settled(runs: 1))
        await h.clock.advance(by: .milliseconds(999))
        #expect(h.probe.started == 1)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await eventually { h.probe.started == 2 })
    }

    @Test("间隔设成 nil：歇着，不留计时器")
    func restsWhileTheIntervalIsNilAndLeavesNoTimer() async {
        let h = PollHarness(interval: .seconds(1))
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))

        h.loop.interval = nil

        #expect(h.clock.sleeperCount == 0)
        await h.clock.advance(by: .seconds(60))
        #expect(h.probe.started == 1)
    }

    @Test("歇下来的时候有一次在跑：让它跑完，然后一直歇着")
    func letsARunUnderWayFinishThenWaitsForGood() async {
        let h = PollHarness(interval: .seconds(1))
        defer { h.loop.stop() }
        h.probe.gated = true
        h.loop.start()
        #expect(await eventually { h.probe.started == 1 })

        h.loop.interval = nil
        h.probe.release()
        #expect(await h.settled(runs: 1, clockArmed: false))

        await h.clock.advance(by: .seconds(60))
        #expect(h.probe.started == 1)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("从歇着改回有间隔：立刻跑一次，再按新节奏")
    func runsAtOnceWhenItStopsRestingThenKeepsTheNewPace() async {
        let h = PollHarness(interval: nil)
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1, clockArmed: false))

        h.loop.interval = .seconds(3)

        #expect(await h.settled(runs: 2))
        await h.clock.advance(by: .milliseconds(2999))
        #expect(h.probe.started == 2)
        await h.clock.advance(by: .milliseconds(1))
        #expect(await eventually { h.probe.started == 3 })
    }

    @Test("一开始就歇着：也跑一次，页面才有东西可显示")
    func stillRunsOnceWhenItStartsOutResting() async {
        let h = PollHarness(interval: nil)
        defer { h.loop.stop() }

        h.loop.start()
        #expect(await h.settled(runs: 1, clockArmed: false))
        await h.clock.advance(by: .seconds(60))

        #expect(h.probe.started == 1)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("歇着的时候也能手动刷新，而且不会因此挂上计时器")
    func runsOnDemandWhileRestingWithoutStartingAClock() async {
        let h = PollHarness(interval: nil)
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1, clockArmed: false))

        await h.loop.refresh()

        #expect(h.probe.started == 2)
        #expect(h.clock.sleeperCount == 0)
    }

    @Test("歇着的时候回到前台：不补跑")
    func staysPutWhenReturningToTheForegroundWhileResting() async {
        let h = PollHarness(interval: .seconds(1))
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1))
        h.loop.interval = nil

        h.loop.pause()
        h.loop.resume()
        await h.clock.advance(by: .seconds(60))

        #expect(h.probe.started == 1)
    }

    @Test("在后台时从歇着改回有间隔：等回到前台才跑")
    func waitsForTheForegroundWhenItStopsRestingInTheBackground() async {
        let h = PollHarness(interval: nil)
        defer { h.loop.stop() }
        h.loop.start()
        #expect(await h.settled(runs: 1, clockArmed: false))
        h.loop.pause()

        h.loop.interval = .seconds(1)
        await h.clock.advance(by: .seconds(10))
        #expect(h.probe.started == 1)

        h.loop.resume()
        #expect(await eventually { h.probe.started == 2 })
    }
}
