import Foundation
import Observation

/// CalendarMode 是盈亏日历的两种粒度：一个月的每一天，或一年的十二个月。
enum CalendarMode: String, CaseIterable, Sendable {
    case month, year
}

extension CalendarMode {
    /// title 是粒度选择器里的文字。
    var title: String {
        switch self {
        case .month: FundReturnMessages.monthMode
        case .year: FundReturnMessages.yearMode
        }
    }
}

/// ProfitCalendarModel 是盈亏日历的翻页状态：粒度、翻到哪一年哪一月、点中了哪一格。
/// 对应 Web `ProfitCalendar.vue` 里的几个 ref；年月从服务器的「今天」起算，「今天」变了（跨天后重读）就回到今天所在的月。
@MainActor @Observable
final class ProfitCalendarModel {
    private(set) var mode: CalendarMode = .month
    private(set) var year: Int
    private(set) var month: Int
    /// selected 是点中的一格：月视图里是那天的日期（`2026-11-23`），年视图里是那个月（`2026-11`）。
    private(set) var selected: String?

    /// 「今天」写得不对时从 1970 年 1 月起：不会发生（服务器给的），但不能因此崩。
    init(today: String) {
        let parts = FundDates.strictParts(today)
        year = parts?.year ?? 1970
        month = parts?.month ?? 1
    }

    /// resync 在服务器的「今天」变了之后调用：回到今天所在的月，点中的放掉。
    func resync(today: String) {
        guard let parts = FundDates.strictParts(today) else { return }
        year = parts.year
        month = parts.month
        selected = nil
    }

    func setMode(_ mode: CalendarMode) {
        guard mode != self.mode else { return }
        self.mode = mode
        selected = nil
    }

    /// title 是翻页器中间的标题：月视图「2026-11」，年视图「2026年」。
    var title: String {
        mode == .month
            ? FundReturnMessages.monthTitle(year: year, month: month) : FundReturnMessages.yearTitle(year: year)
    }

    func canGoPrevious(firstDate: String?) -> Bool {
        mode == .month
            ? FundCalendar.canGoToPreviousMonth(year: year, month: month, firstDate: firstDate)
            : FundCalendar.canGoToPreviousYear(year: year, firstDate: firstDate)
    }

    func canGoNext(today: String) -> Bool {
        mode == .month
            ? FundCalendar.canGoToNextMonth(year: year, month: month, today: today)
            : FundCalendar.canGoToNextYear(year: year, today: today)
    }

    /// previous 翻到上一期；到头了什么也不做。
    func previous(firstDate: String?) {
        guard canGoPrevious(firstDate: firstDate) else { return }
        shift(by: -1)
    }

    func next(today: String) {
        guard canGoNext(today: today) else { return }
        shift(by: 1)
    }

    /// select 点一格选中那一天；已选中再点同一格仍保持选中（日历没有「无选中」状态）。
    func select(_ key: String) {
        selected = key
    }

    /// applyDefaultSelection 在月视图下选中默认日期：有「今天」选今天，否则选这个月最后一个有记录的净值日。
    func applyDefaultSelection(history: FundHistory) {
        guard mode == .month else {
            selected = nil
            return
        }
        let cells = FundCalendar.monthCells(
            year: year, month: month, today: history.today, firstDate: history.firstDate,
            latestDate: history.latestDate, dailyByDate: FundCalendar.dailyByDate(history.points),
            restDays: Set(history.restDays))
        selected = FundCalendar.defaultSelectedDate(
            year: year, month: month, today: history.today, points: history.points, cells: cells)
    }

    private func shift(by delta: Int) {
        selected = nil
        if mode == .year {
            year += delta
        } else {
            let moved = FundCalendar.shiftMonth(year: year, month: month, by: delta)
            year = moved.year
            month = moved.month
        }
    }
}
