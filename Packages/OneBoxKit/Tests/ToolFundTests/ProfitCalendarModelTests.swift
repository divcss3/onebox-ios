import Testing

@testable import ToolFund

@MainActor
struct ProfitCalendarModelTests {
    @Test("起点是服务器「今天」所在的月，月视图")
    func startsAtToday() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        #expect(model.mode == .month)
        #expect(model.year == 2026 && model.month == 12)
        #expect(model.title == "2026-12")
        #expect(model.selected == nil)
    }

    @Test("年视图的标题带「年」；月视图的月份补成两位")
    func titles() {
        let model = ProfitCalendarModel(today: "2026-03-08")
        #expect(model.title == "2026-03")
        model.setMode(.year)
        #expect(model.title == "2026年")
    }

    @Test("翻月：往前往后，跨年时年份跟着变；到头了翻不动")
    func monthNavigation() {
        let model = ProfitCalendarModel(today: "2026-02-10")
        #expect(model.canGoNext(today: "2026-02-10") == false)
        model.next(today: "2026-02-10")
        #expect(model.title == "2026-02", "今天所在的月之后翻不动")
        #expect(model.canGoPrevious(firstDate: "2025-11-20"))
        model.previous(firstDate: "2025-11-20")
        #expect(model.title == "2026-01")
        model.previous(firstDate: "2025-11-20")
        #expect(model.title == "2025-12", "跨年")
        model.previous(firstDate: "2025-11-20")
        #expect(model.title == "2025-11")
        #expect(!model.canGoPrevious(firstDate: "2025-11-20"))
        model.previous(firstDate: "2025-11-20")
        #expect(model.title == "2025-11", "最早一条记录所在的月之前翻不动")
        model.next(today: "2026-02-10")
        #expect(model.title == "2025-12")
    }

    @Test("没有任何记录就不能往前翻")
    func noRecordsNoPrevious() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        #expect(!model.canGoPrevious(firstDate: nil))
        model.previous(firstDate: nil)
        #expect(model.title == "2026-12")
    }

    @Test("翻年：一次一年，到头了翻不动；换粒度时年月都留着")
    func yearNavigation() {
        let model = ProfitCalendarModel(today: "2027-03-08")
        model.previous(firstDate: "2026-08-17")
        #expect(model.title == "2027-02")
        model.setMode(.year)
        #expect(model.canGoPrevious(firstDate: "2026-08-17"))
        model.previous(firstDate: "2026-08-17")
        #expect(model.title == "2026年")
        #expect(!model.canGoPrevious(firstDate: "2026-08-17"))
        model.previous(firstDate: "2026-08-17")
        #expect(model.title == "2026年")
        model.setMode(.month)
        #expect(model.title == "2026-02", "翻年时月份没变")
        #expect(model.canGoNext(today: "2027-03-08"))
        model.setMode(.year)
        model.next(today: "2027-03-08")
        #expect(model.title == "2027年")
        model.next(today: "2027-03-08")
        #expect(model.title == "2027年", "今年之后翻不动")
    }

    @Test("点一格选中，再点同一格仍保持；点另一格换成另一格")
    func selecting() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        #expect(model.selected == "2026-12-03")
        model.select("2026-12-04")
        #expect(model.selected == "2026-12-04")
        model.select("2026-12-04")
        #expect(model.selected == "2026-12-04")
    }

    @Test("翻页、换粒度都放掉选中的格子")
    func navigationClearsTheSelection() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.previous(firstDate: "2026-01-02")
        #expect(model.selected == nil)
        model.select("2026-11-03")
        model.setMode(.year)
        #expect(model.selected == nil)
        model.select("2026-11")
        model.previous(firstDate: "2025-01-02")
        #expect(model.selected == nil)
    }

    @Test("翻不动的时候选中的格子不动")
    func blockedNavigationKeepsTheSelection() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.next(today: "2026-12-08")
        #expect(model.selected == "2026-12-03")
        model.previous(firstDate: nil)
        #expect(model.selected == "2026-12-03")
    }

    @Test("服务器的「今天」变了：回到今天所在的月，选中的放掉，粒度不变")
    func resync() {
        let model = ProfitCalendarModel(today: "2026-12-31")
        model.previous(firstDate: "2026-01-02")
        model.setMode(.year)
        model.select("2026-11")
        model.resync(today: "2027-01-01")
        #expect(model.mode == .year)
        #expect(model.year == 2027 && model.month == 1)
        #expect(model.selected == nil)
    }

    @Test("今天写得不对：不崩，不挪动")
    func garbageToday() {
        let model = ProfitCalendarModel(today: "garbage")
        #expect(model.year == 1970 && model.month == 1)
        model.resync(today: "also garbage")
        #expect(model.year == 1970 && model.month == 1)
    }

    @Test("换成同一个粒度不放掉选中的格子")
    func sameModeKeepsTheSelection() {
        let model = ProfitCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.setMode(.month)
        #expect(model.selected == "2026-12-03")
    }
}
