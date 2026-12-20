import Testing

@testable import ToolFund

@MainActor
struct ReturnViewModelTests {
    @Test("默认：最近 1 年，累计收益曲线，没有选中的日子")
    func defaults() {
        let model = ReturnViewModel()
        #expect(model.range == .days365)
        #expect(model.mode == .chart)
        #expect(model.selectedIndex == nil)
    }

    @Test("换区间放掉选中的日子：下标指的已不是同一天")
    func changingTheRangeClearsTheSelection() {
        let model = ReturnViewModel()
        model.select(3, count: 10)
        #expect(model.selectedIndex == 3)
        model.setRange(.days90)
        #expect(model.range == .days90)
        #expect(model.selectedIndex == nil)
    }

    @Test("换看法同样放掉选中的日子")
    func changingTheModeClearsTheSelection() {
        let model = ReturnViewModel()
        model.select(3, count: 10)
        model.setMode(.calendar)
        #expect(model.mode == .calendar)
        #expect(model.selectedIndex == nil)
    }

    @Test("选的还是当前这个区间或看法：什么也不动，选中的留着")
    func choosingTheSameThingKeepsTheSelection() {
        let model = ReturnViewModel()
        model.select(3, count: 10)
        model.setRange(.days365)
        model.setMode(.chart)
        #expect(model.selectedIndex == 3)
    }

    @Test("选一天：下标要在区间里；放掉用 nil；再点同一天的取消由图的覆盖层做，这里照单收")
    func selecting() {
        let model = ReturnViewModel()
        model.select(0, count: 5)
        #expect(model.selectedIndex == 0)
        model.select(4, count: 5)
        #expect(model.selectedIndex == 4)
        model.select(5, count: 5)
        #expect(model.selectedIndex == 4, "超出区间的不收，原来选的留着")
        model.select(-1, count: 5)
        #expect(model.selectedIndex == 4)
        model.select(4, count: 5)
        #expect(model.selectedIndex == 4, "不在这里切换")
        model.select(nil, count: 5)
        #expect(model.selectedIndex == nil)
        model.select(0, count: 0)
        #expect(model.selectedIndex == nil, "没有数据时什么也选不了")
    }

    @Test("数据换了、点变少：选中的下标落到区间外面就放掉，还在里面的留着")
    func clamping() {
        let model = ReturnViewModel()
        model.select(7, count: 10)
        model.clamp(count: 8)
        #expect(model.selectedIndex == 7)
        model.clamp(count: 7)
        #expect(model.selectedIndex == nil)
        model.select(2, count: 10)
        model.clamp(count: 0)
        #expect(model.selectedIndex == nil)
    }

    @Test("统计用持仓页读到的「今天」；那边没读到就用曲线自己带的")
    func todayFallsBack() {
        let history = sampleHistory(
            today: "2026-12-08",
            points: [point("2026-11-01", daily: 1, total: 10), point("2026-12-07", daily: 2, total: 30)])
        let model = ReturnViewModel()
        model.setRange(.days30)
        // 以持仓页的今天（2027-01-20）算，30 天前是 2026-12-21，两个点都在区间外。
        #expect(model.stats(history: history, today: "2027-01-20").filtered.isEmpty)
        #expect(model.stats(history: history, today: nil).filtered.map(\.date) == ["2026-12-07"])
    }

    @Test("统计跟着区间走")
    func statsFollowTheRange() {
        let history = sampleHistory(
            today: "2026-12-08",
            points: [point("2026-06-01", daily: 1, total: 10), point("2026-12-07", daily: 2, total: 30)])
        let model = ReturnViewModel()
        #expect(model.stats(history: history, today: nil).periodReturn == 30, "默认近 1 年两个点都在区间里")
        model.setRange(.days30)
        #expect(model.stats(history: history, today: nil).periodReturn == 20, "近 30 天只有后一个点，减去之前最近的 10")
        model.setRange(.all)
        #expect(model.stats(history: history, today: nil).periodReturn == 30)
    }
}
