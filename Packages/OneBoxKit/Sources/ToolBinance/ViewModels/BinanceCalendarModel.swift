import Foundation
import Observation

/// BinanceCalendarMode 是盈亏日历的两种粒度：一个月的每一天，或一年的十二个月。
enum BinanceCalendarMode: String, CaseIterable, Sendable {
    case month, year
}

extension BinanceCalendarMode {
    /// title 是粒度选择器里的文字。
    var title: String {
        switch self {
        case .month: BinanceStatsMessages.monthMode
        case .year: BinanceStatsMessages.yearMode
        }
    }
}

/// BinanceCalendarModel 是盈亏日历的翻页状态：粒度、翻到哪一年哪一月、点中了哪一天。
/// 对应 Web `PnlCalendar.vue` 里的几个 ref；年月从云服务的「今天」起算，「今天」变了（过了北京零点后重读）就回到今天所在的月，免得停在上个月。
@MainActor @Observable
final class BinanceCalendarModel {
    private(set) var mode: BinanceCalendarMode = .month
    private(set) var year: Int
    private(set) var month: Int
    /// selected 是点中的一天（月视图里那一格的日期，`2026-11-24`）；年视图里没有可点的格子。
    private(set) var selected: String?

    /// 「今天」写得不对时从 1970 年 1 月起：不会发生（云服务给的），但不能因此崩。
    init(today: String) {
        let parts = BinanceDates.parts(today)
        year = parts?.year ?? 1970
        month = parts?.month ?? 1
    }

    /// resync 在云服务的「今天」变了之后调用：回到今天所在的月，点中的放掉，粒度不变。
    func resync(today: String) {
        guard let parts = BinanceDates.parts(today) else { return }
        year = parts.year
        month = parts.month
        selected = nil
    }

    func setMode(_ mode: BinanceCalendarMode) {
        guard mode != self.mode else { return }
        self.mode = mode
        selected = nil
    }

    /// title 是翻页器中间的标题：月视图「2026-11」，年视图「2026年」。
    var title: String {
        mode == .month
            ? BinanceStatsMessages.monthTitle(year: year, month: month) : BinanceStatsMessages.yearTitle(year: year)
    }

    func canGoPrevious(first: String) -> Bool {
        mode == .month
            ? BinanceCalendar.canGoToPreviousMonth(year: year, month: month, first: first)
            : BinanceCalendar.canGoToPreviousYear(year: year, first: first)
    }

    func canGoNext(today: String) -> Bool {
        mode == .month
            ? BinanceCalendar.canGoToNextMonth(year: year, month: month, today: today)
            : BinanceCalendar.canGoToNextYear(year: year, today: today)
    }

    /// previous 翻到上一期；到头了什么也不做。
    func previous(first: String) {
        guard canGoPrevious(first: first) else { return }
        shift(by: -1)
    }

    func next(today: String) {
        guard canGoNext(today: today) else { return }
        shift(by: 1)
    }

    /// select 点一天：点中已经选中的那天就放掉。
    func select(_ date: String) {
        selected = selected == date ? nil : date
    }

    private func shift(by delta: Int) {
        selected = nil
        if mode == .year {
            year += delta
        } else {
            let moved = BinanceCalendar.shiftMonth(year: year, month: month, by: delta)
            year = moved.year
            month = moved.month
        }
    }
}
