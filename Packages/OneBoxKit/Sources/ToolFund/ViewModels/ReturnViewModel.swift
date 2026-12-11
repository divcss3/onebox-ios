import Foundation
import Observation

/// ReturnMode 是「收益」卡的两种看法：累计收益曲线，或单日盈亏日历。
enum ReturnMode: String, CaseIterable, Sendable {
    case chart, calendar
}

extension ReturnMode {
    /// title 是看法选择器里的文字。
    var title: String {
        switch self {
        case .chart: FundReturnMessages.viewChart
        case .calendar: FundReturnMessages.viewCalendar
        }
    }
}

/// ReturnViewModel 是「收益」卡上用户选的东西：区间、看法，以及曲线上选中的那一天。
/// 换区间或换看法后，下标指的就不是同一天了，选中的要放掉（与 Web `FundView.vue` 的 `watch([range, viewMode])` 一致）。
@MainActor @Observable
final class ReturnViewModel {
    /// range 是曲线与统计用的区间，默认最近 30 天。
    private(set) var range: FundRange = .days30
    private(set) var mode: ReturnMode = .chart
    /// selectedIndex 是曲线上选中的点在当前区间里的下标。
    private(set) var selectedIndex: Int?

    func setRange(_ range: FundRange) {
        guard range != self.range else { return }
        self.range = range
        selectedIndex = nil
    }

    func setMode(_ mode: ReturnMode) {
        guard mode != self.mode else { return }
        self.mode = mode
        selectedIndex = nil
    }

    /// select 选中曲线上的一天，`nil` 是放掉；超出区间的下标不收。
    /// 「再点一下同一天取消」是图的覆盖层做的（它把 `nil` 交过来），这里不再切换一次。
    func select(_ index: Int?, count: Int) {
        guard let index else {
            selectedIndex = nil
            return
        }
        guard (0..<count).contains(index) else { return }
        selectedIndex = index
    }

    /// clamp 在数据换了之后调用：选中的下标已经落到区间外面就放掉（与 Web 的 `ReturnChart.vue` 一致）。
    func clamp(count: Int) {
        if let selectedIndex, selectedIndex >= count { self.selectedIndex = nil }
    }

    /// stats 是当前区间的统计与点。「今天」优先用持仓页读到的（与 Web 一致），那边没读到就用曲线自己带的。
    func stats(history: FundHistory, today: String?) -> RangeStats {
        FundRangeMath.stats(history.points, today: today ?? history.today, range: range)
    }
}
