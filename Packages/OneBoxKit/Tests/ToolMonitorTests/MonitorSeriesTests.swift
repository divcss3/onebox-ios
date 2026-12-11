import Foundation
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `series.test.ts`。
struct MonitorSeriesTests {
    // MARK: timeGrid

    @Test("时间格以服务器此刻为右端，一步一步往回走")
    func gridEndsAtNow() {
        #expect(Series.timeGrid(now: 1000, step: 1, seconds: 5) == [996, 997, 998, 999, 1000])
    }

    @Test("右端和步长对齐，与服务器给时间桶对齐的方式一致")
    func gridLinesTheEndUpWithTheStep() {
        #expect(Series.timeGrid(now: 1003, step: 10, seconds: 60) == [950, 960, 970, 980, 990, 1000])
    }

    @Test("整个范围里每个步长一格")
    func oneSlotPerStep() {
        let grid = Series.timeGrid(now: 1_000_000, step: 300, seconds: 3600)
        #expect(grid.count == 12)
        #expect(grid.last == 999_900)
        #expect(grid.first == 999_900 - 11 * 300)
    }

    @Test("步长没有意义时一格也没有")
    func noSlotsForANonsensicalStep() {
        #expect(Series.timeGrid(now: 1000, step: 0, seconds: 60).isEmpty)
        #expect(Series.timeGrid(now: 1000, step: -1, seconds: 60).isEmpty)
    }

    @Test("四个范围的格数就是秒数除以服务器的步长")
    func gridSizesPerRange() {
        for (range, count) in [(HistoryRange.live, 300), (.hour, 360), (.day, 1440), (.week, 2016)] {
            let grid = Series.timeGrid(now: 1_796_695_200, step: stepSeconds(of: range), seconds: range.seconds)
            #expect(grid.count == count, "\(range)")
        }
    }

    // MARK: merge

    @Test("从空开始")
    func mergeStartsFromNothing() {
        let incoming = [makePoint(1), makePoint(2)]
        #expect(Series.merge(existing: [], incoming: incoming, cutoff: 0) == incoming)
    }

    @Test("只收比最后一个点更新的，重复的忽略")
    func mergeAppendsWhatIsNewer() {
        let merged = Series.merge(
            existing: [makePoint(1), makePoint(2)], incoming: [makePoint(2, cpu: 99), makePoint(3), makePoint(4)],
            cutoff: 0)
        #expect(merged.map(\.t) == [1, 2, 3, 4])
        #expect(merged[1].cpu == 30)
    }

    @Test("滑出窗口的点丢掉")
    func mergeLetsGoOfWhatSlidOut() {
        let merged = Series.merge(
            existing: [makePoint(1), makePoint(2), makePoint(3)], incoming: [makePoint(4)], cutoff: 2)
        #expect(merged.map(\.t) == [3, 4])
    }

    @Test("什么都没变时原样交回，下游不用重画")
    func mergeHandsBackTheSameListWhenNothingChanged() {
        let existing = [makePoint(5), makePoint(6)]
        #expect(Series.merge(existing: existing, incoming: [], cutoff: 0) == existing)
        #expect(Series.merge(existing: existing, incoming: [makePoint(6), makePoint(5)], cutoff: 0) == existing)
    }

    @Test("没有新点时照样修剪")
    func mergeStillTrimsWhenNothingIsNew() {
        let merged = Series.merge(
            existing: [makePoint(1), makePoint(2), makePoint(3)], incoming: [], cutoff: 1)
        #expect(merged.map(\.t) == [2, 3])
    }

    @Test("已经在窗口之外的点不收")
    func mergeDoesNotTakeOutsideThePoints() {
        let merged = Series.merge(
            existing: [], incoming: [makePoint(1), makePoint(2), makePoint(10)], cutoff: 5)
        #expect(merged.map(\.t) == [10])
    }

    @Test("已有的点全都滑出窗口时清空，再收新的")
    func mergeDropsEverythingThatSlidOut() {
        let merged = Series.merge(existing: [makePoint(1), makePoint(2)], incoming: [makePoint(9)], cutoff: 5)
        #expect(merged.map(\.t) == [9])
    }

    // MARK: align

    private let grid = [10, 20, 30, 40]

    @Test("每个点放进自己的格子，没有点的格子留空")
    func alignPutsEveryPointInItsSlot() {
        let rows = Series.align(grid: grid, points: [makePoint(20, cpu: 2), makePoint(40, cpu: 4)])
        #expect(rows == [nil, makePoint(20, cpu: 2), nil, makePoint(40, cpu: 4)])
    }

    @Test("格子之外的点丢弃")
    func alignIgnoresPointsOutsideTheGrid() {
        let rows = Series.align(grid: grid, points: [makePoint(0), makePoint(50), makePoint(30, cpu: 3)])
        #expect(rows == [nil, nil, makePoint(30, cpu: 3), nil])
    }

    @Test("略微偏离的点吸附到最近的一格，而不是丢掉")
    func alignSnapsToTheNearestSlot() {
        #expect(Series.align(grid: grid, points: [makePoint(21, cpu: 2)]) == [nil, makePoint(21, cpu: 2), nil, nil])
    }

    @Test("恰在两格正中间的点往后一格，与 JavaScript 的 Math.round 一致")
    func alignRoundsHalfwayUp() {
        #expect(Series.align(grid: grid, points: [makePoint(25, cpu: 2)]) == [nil, nil, makePoint(25, cpu: 2), nil])
        // 第一格往前半格：Math.round(-0.5) 是 0，仍在格子里；四舍五入远离零的取法会得到 -1 而丢掉它。
        #expect(Series.align(grid: grid, points: [makePoint(5, cpu: 2)]) == [makePoint(5, cpu: 2), nil, nil, nil])
    }

    @Test("两个点落在同一格时留后到的")
    func alignKeepsTheLaterOfTwo() {
        let rows = Series.align(grid: grid, points: [makePoint(20, cpu: 1), makePoint(21, cpu: 2)])
        #expect(rows[1] == makePoint(21, cpu: 2))
    }

    @Test("空的时间格不出错")
    func alignCopesWithAnEmptyGrid() {
        #expect(Series.align(grid: [], points: [makePoint(1)]).isEmpty)
    }

    @Test("只有一格的时间格不出错")
    func alignCopesWithASingleSlot() {
        #expect(Series.align(grid: [10], points: [makePoint(10, cpu: 1)]) == [makePoint(10, cpu: 1)])
    }

    @Test("步长为零的格子不崩，点也不属于任何一格")
    func alignCopesWithAZeroStep() {
        #expect(Series.align(grid: [10, 10], points: [makePoint(10), makePoint(12)]).compactMap { $0 }.isEmpty)
    }

    // MARK: pluck 与 lastValue

    @Test("pluck 取每一格里的一个指标，空格保持空")
    func pluckKeepsTheHoles() {
        let values = Series.pluck([makePoint(1, cpu: 5), nil, makePoint(3, cpu: 7)], .cpu)
        #expect(values == [5, nil, 7])
    }

    @Test("pluck 能取到十一个指标的每一个")
    func pluckReadsEveryKey() {
        let point = makePoint(
            1, cpu: 1, user: 2, system: 3, mem: 4, cache: 5, swap: 6, rx: 7, tx: 8, diskRead: 9, diskWrite: 10,
            load1: 11)
        let values = HistoryKey.allCases.map { Series.pluck([point], $0) }
        #expect(values == (1...11).map { [Double($0)] })
    }

    @Test("lastValue 是最新的一个读数")
    func lastValueIsTheNewest() {
        #expect(Series.lastValue([1, 2, nil, 3, nil]) == 3)
    }

    @Test("lastValue 一个读数都没有时是 nil")
    func lastValueIsNilWhenThereIsNone() {
        #expect(Series.lastValue([nil, nil]) == nil)
        #expect(Series.lastValue([]) == nil)
    }
}
