import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ReturnSectionView 是「收益」一块：最上是累计收益与单日盈亏的切换，统计、曲线或日历，曲线区间选择在图下方。
/// 读取的各种状态都在容器里（与 Web 一致）：加载中是骨架、失败带「重试」、没有历史一句话；
/// 重试读的是整页（列表与曲线一起），与 Web 的 `load` 一致。
struct ReturnSectionView: View {
    let funds: FundsViewModel
    let history: FundHistoryModel

    @State private var model = ReturnViewModel()

    var body: some View {
        GroupedSection(FundReturnMessages.title) {
            LoadStateView(
                history.state, failureTitle: FundReturnMessages.loadFailureTitle,
                emptyText: FundReturnMessages.empty, isEmpty: { $0.points.isEmpty },
                refreshFailed: history.refreshFailed, retry: { Task { await funds.refresh() } }
            ) { data in
                ReturnContentView(model: model, history: data, today: funds.payload?.today)
            }
            .padding(Spacing.lg)
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.returns")
    }
}

/// ReturnContentView 是读到曲线之后的内容：看法切换、统计、提示与图或日历。
/// 日历的翻页状态放在这里：统计行要跟着日历翻到的月份或年份变，而日历格子在下面，两处共用同一份。
private struct ReturnContentView: View {
    let model: ReturnViewModel
    let history: FundHistory
    let today: String?
    @State private var calendar: ProfitCalendarModel

    init(model: ReturnViewModel, history: FundHistory, today: String?) {
        self.model = model
        self.history = history
        self.today = today
        _calendar = State(initialValue: ProfitCalendarModel(today: history.today))
    }

    private var mode: Binding<ReturnMode> {
        Binding(get: { model.mode }, set: { model.setMode($0) })
    }

    private var range: Binding<FundRange> {
        Binding(get: { model.range }, set: { model.setRange($0) })
    }

    var body: some View {
        let rangeStats = model.stats(history: history, today: today)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            SegmentedChoice(
                label: FundReturnMessages.viewLabel, options: ReturnMode.allCases, selection: mode,
                title: { $0.title }, identifier: "fund.returns.mode")
            stats(rangeStats: rangeStats)
            switch model.mode {
            case .chart:
                ReturnChartPanel(model: model, points: rangeStats.filtered)
                Divider().overlay(Token.line.opacity(0.7))
                FundRangeChipRow(selection: range)
            case .calendar:
                ProfitCalendarView(history: history, calendar: calendar)
            }
        }
        // 数据换了（净值公布、写操作之后），选中的下标可能落到区间外面。
        .onChange(of: rangeStats.filtered.count) { _, count in model.clamp(count: count) }
        // 隔夜开着页面时服务器的「今天」会变，日历要回到新的一天所在的月。
        .onChange(of: history.today) { _, today in
            calendar.resync(today: today)
            calendar.applyDefaultSelection(history: history)
        }
        .onAppear { calendar.applyDefaultSelection(history: history) }
        .onChange(of: calendar.year) { _, _ in calendar.applyDefaultSelection(history: history) }
        .onChange(of: calendar.month) { _, _ in calendar.applyDefaultSelection(history: history) }
        .onChange(of: calendar.mode) { _, _ in calendar.applyDefaultSelection(history: history) }
        .onChange(of: model.mode) { _, mode in
            if mode == .calendar { calendar.applyDefaultSelection(history: history) }
        }
        .haptic(.selection, trigger: model.range)
        .haptic(.selection, trigger: model.mode)
    }

    @ViewBuilder private func stats(rangeStats: RangeStats) -> some View {
        switch model.mode {
        case .chart:
            ReturnStatsHeader(
                periodTitle: FundReturnMessages.periodReturn, periodReturn: rangeStats.periodReturn,
                winDays: rangeStats.winDays, lossDays: rangeStats.lossDays,
                returnRate: FundReturnPresentation.rate(rangeStats))
        case .calendar:
            let calendarStats =
                calendar.mode == .month
                ? FundCalendar.monthStats(history.points, year: calendar.year, month: calendar.month)
                : FundCalendar.yearStats(history.points, year: calendar.year)
            let periodTitle =
                calendar.mode == .month ? FundReturnMessages.monthPeriodReturn : FundReturnMessages.yearPeriodReturn
            ReturnStatsHeader(
                periodTitle: periodTitle, periodReturn: calendarStats.periodReturn,
                winDays: calendarStats.winDays, lossDays: calendarStats.lossDays,
                returnRate: FundReturnPresentation.rate(calendarStats))
        }
    }
}

/// ReturnChartPanel 是曲线与提示条：选中后左边换成那一天的读数，右边仍是区间日期。
private struct ReturnChartPanel: View {
    let model: ReturnViewModel
    let points: [FundHistoryPoint]

    @ScaledMetric(relativeTo: .caption) private var hintHeight = 36.0

    private var selection: Binding<Int?> {
        Binding(get: { model.selectedIndex }, set: { model.select($0, count: points.count) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            hintBar
            if !points.isEmpty {
                ReturnChartView(points: points, selection: selection)
            }
        }
    }

    @ViewBuilder private var hintBar: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            hintLeading
            Spacer(minLength: Spacing.xs)
            if let range = FundReturnPresentation.chartDateRange(points) {
                Text(verbatim: range)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .accessibilityIdentifier("fund.returns.dateRange")
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: hintHeight, alignment: .leading)
        .background(Token.shade.opacity(0.06), in: .rect(cornerRadius: Radius.control))
    }

    @ViewBuilder private var hintLeading: some View {
        if let readout = FundReturnPresentation.readout(points, selected: model.selectedIndex) {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: readout.date)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.ink)
                Text(verbatim: FundFormat.money(readout.value, sign: true))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(FundFormat.tone(readout.value).style)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FundReturnPresentation.readoutText(readout))
            .accessibilityIdentifier("fund.returns.readout")
        } else {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "hand.draw")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                    .accessibilityHidden(true)
                Text(points.isEmpty ? FundReturnMessages.noData : FundReturnMessages.scrubHint)
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(points.isEmpty ? FundReturnMessages.noData : FundReturnMessages.scrubHint)
            .accessibilityIdentifier("fund.returns.readout")
        }
    }
}
