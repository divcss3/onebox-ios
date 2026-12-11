import Testing

@testable import ToolBinance

/// 翻页状态对齐 Web `PnlCalendar.vue` 里的几个 ref：起点是云服务说的「今天」所在的月；翻页受记账起点与今天约束；
/// 过了北京零点「今天」换了一天，日历回到今天所在的月。点一天看明细是 iOS 才有的（Web 靠鼠标悬停）。
@MainActor
struct BinanceCalendarModelTests {
    @Test("起点是云服务「今天」所在的月，月视图，没有选中的格子")
    func startsAtToday() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        #expect(model.mode == .month)
        #expect(model.year == 2026 && model.month == 12)
        #expect(model.title == "2026-12")
        #expect(model.selected == nil)
    }

    @Test("月视图的月份补成两位；年视图的标题带「年」")
    func titles() {
        let model = BinanceCalendarModel(today: "2026-03-08")
        #expect(model.title == "2026-03")
        model.setMode(.year)
        #expect(model.title == "2026年")
    }

    @Test("翻月：往前往后，跨年时年份跟着变；到头了翻不动")
    func monthNavigation() {
        let model = BinanceCalendarModel(today: "2026-02-10")
        #expect(!model.canGoNext(today: "2026-02-10"))
        model.next(today: "2026-02-10")
        #expect(model.title == "2026-02", "今天所在的月之后翻不动")
        #expect(model.canGoPrevious(first: "2025-11-20"))
        model.previous(first: "2025-11-20")
        #expect(model.title == "2026-01")
        model.previous(first: "2025-11-20")
        #expect(model.title == "2025-12", "跨年")
        model.previous(first: "2025-11-20")
        #expect(model.title == "2025-11")
        #expect(!model.canGoPrevious(first: "2025-11-20"))
        model.previous(first: "2025-11-20")
        #expect(model.title == "2025-11", "记账起点所在的月之前翻不动")
        model.next(today: "2026-02-10")
        #expect(model.title == "2025-12")
    }

    @Test("翻年：一次一年，到头了翻不动；换粒度时年月都留着")
    func yearNavigation() {
        let model = BinanceCalendarModel(today: "2027-03-08")
        model.previous(first: "2026-08-17")
        #expect(model.title == "2027-02")
        model.setMode(.year)
        #expect(model.canGoPrevious(first: "2026-08-17"))
        model.previous(first: "2026-08-17")
        #expect(model.title == "2026年")
        #expect(!model.canGoPrevious(first: "2026-08-17"))
        model.previous(first: "2026-08-17")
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

    @Test("记账起点写得不对就不能往前翻")
    func garbageFirstNeverGoesBack() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        #expect(!model.canGoPrevious(first: ""))
        model.previous(first: "")
        #expect(model.title == "2026-12")
    }

    @Test("点一天选中，再点同一天放掉；点另一天换成另一天")
    func selecting() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        #expect(model.selected == "2026-12-03")
        model.select("2026-12-04")
        #expect(model.selected == "2026-12-04")
        model.select("2026-12-04")
        #expect(model.selected == nil)
    }

    @Test("翻页、换粒度都放掉选中的那一天")
    func navigationClearsTheSelection() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.previous(first: "2026-01-02")
        #expect(model.selected == nil)
        model.select("2026-11-03")
        model.setMode(.year)
        #expect(model.selected == nil)
        model.select("2026-11-03")
        model.previous(first: "2025-01-02")
        #expect(model.selected == nil)
    }

    @Test("翻不动的时候选中的那一天不动")
    func blockedNavigationKeepsTheSelection() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.next(today: "2026-12-08")
        #expect(model.selected == "2026-12-03")
        model.previous(first: "2026-12-01")
        #expect(model.selected == "2026-12-03")
    }

    @Test("云服务的「今天」变了：回到今天所在的月，选中的放掉，粒度不变")
    func resync() {
        let model = BinanceCalendarModel(today: "2026-12-31")
        model.previous(first: "2026-01-02")
        model.setMode(.year)
        model.resync(today: "2027-01-01")
        #expect(model.mode == .year)
        #expect(model.year == 2027 && model.month == 1)
        #expect(model.selected == nil)

        model.setMode(.month)
        model.select("2027-01-01")
        model.resync(today: "2027-01-02")
        #expect(model.selected == nil)
    }

    @Test("今天写得不对：不崩，不挪动")
    func garbageToday() {
        let model = BinanceCalendarModel(today: "garbage")
        #expect(model.year == 1970 && model.month == 1)
        model.resync(today: "also garbage")
        #expect(model.year == 1970 && model.month == 1)
    }

    @Test("换成同一个粒度不放掉选中的那一天")
    func sameModeKeepsTheSelection() {
        let model = BinanceCalendarModel(today: "2026-12-08")
        model.select("2026-12-03")
        model.setMode(.month)
        #expect(model.selected == "2026-12-03")
    }

    @Test("粒度选择器上的字与 Web 一致：月、年")
    func modeTitles() {
        #expect(BinanceCalendarMode.allCases.map(\.title) == ["月", "年"])
    }
}
