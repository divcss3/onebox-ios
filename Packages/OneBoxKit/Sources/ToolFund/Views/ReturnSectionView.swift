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
        .onChange(of: history.today) { _, today in calendar.resync(today: today) }
        .haptic(.selection, trigger: model.range)
        .haptic(.selection, trigger: model.mode)
    }

    @ViewBuilder private func stats(rangeStats: RangeStats) -> some View {
        switch model.mode {
        case .chart:
            StatsRowView(
                periodTitle: FundReturnMessages.periodReturn, rateTitle: FundReturnMessages.rate,
                stats: rangeStats)
        case .calendar:
            let calendarStats =
                calendar.mode == .month
                ? FundCalendar.monthStats(history.points, year: calendar.year, month: calendar.month)
                : FundCalendar.yearStats(history.points, year: calendar.year)
            let periodTitle =
                calendar.mode == .month ? FundReturnMessages.monthPeriodReturn : FundReturnMessages.yearPeriodReturn
            let rateTitle = calendar.mode == .month ? FundReturnMessages.monthRate : FundReturnMessages.yearRate
            StatsRowView(periodTitle: periodTitle, rateTitle: rateTitle, calendarStats: calendarStats)
        }
    }
}

/// StatsRowView 是三列统计：盈亏、天数、收益率（成本不是正数时没有第三项）。放不下并排就上下排。
private struct StatsRowView: View {
    let periodTitle: String
    let rateTitle: String
    private let periodReturn: String
    private let winLoss: String
    private let rate: String?
    private let tone: FundTone

    init(periodTitle: String, rateTitle: String, stats: RangeStats) {
        self.periodTitle = periodTitle
        self.rateTitle = rateTitle
        periodReturn = FundReturnPresentation.periodReturn(stats)
        winLoss = FundReturnPresentation.winLoss(stats)
        rate = FundReturnPresentation.rate(stats)
        tone = FundFormat.tone(stats.periodReturn)
    }

    init(periodTitle: String, rateTitle: String, calendarStats: CalendarPeriodStats) {
        self.periodTitle = periodTitle
        self.rateTitle = rateTitle
        periodReturn = FundReturnPresentation.periodReturn(calendarStats)
        winLoss = FundReturnPresentation.winLoss(calendarStats)
        rate = FundReturnPresentation.rate(calendarStats)
        tone = FundFormat.tone(calendarStats.periodReturn)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) { items }
            VStack(alignment: .leading, spacing: Spacing.sm) { items }
        }
    }

    @ViewBuilder private var items: some View {
        stat(periodTitle, periodReturn, color: tone.style, identifier: "fund.returns.periodReturn")
        stat(FundReturnMessages.winLoss, winLoss, color: Token.ink, identifier: "fund.returns.winLoss")
        if let rate {
            stat(rateTitle, rate, color: tone.style, identifier: "fund.returns.rate")
        }
    }

    private func stat(_ title: String, _ value: String, color: Color, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            Text(verbatim: value)
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 合并的标签会用顿号连起来：写明白，读成「标题 数值」，例如「区间收益 +12.00」。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityIdentifier(identifier)
    }
}

/// ReturnChartPanel 是曲线：提示语在统计下面，选中后读数仍出现在提示这一行。
/// 这一行始终占着位置：选中某天才出现的话，会把图往下顶。
private struct ReturnChartPanel: View {
    let model: ReturnViewModel
    let points: [FundHistoryPoint]

    @ScaledMetric(relativeTo: .subheadline) private var readoutHeight = 20.0

    private var selection: Binding<Int?> {
        Binding(get: { model.selectedIndex }, set: { model.select($0, count: points.count) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            hint
            if !points.isEmpty {
                ReturnChartView(points: points, selection: selection)
            }
        }
    }

    /// hint 是图上面的一行：选中某天写那天的累计收益，没选写一句提示。
    /// 一行放不下（大字号）就折行；选中的读数改成日期在上、数值在下，免得「·」孤零零挂在行尾。
    @ViewBuilder private var hint: some View {
        Group {
            if let readout = FundReturnPresentation.readout(points, selected: model.selectedIndex) {
                let value = Text(verbatim: FundFormat.money(readout.value, sign: true))
                    .foregroundStyle(FundFormat.tone(readout.value).style)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.xs) {
                        Text(verbatim: readout.date + " ·").foregroundStyle(.ink)
                        value
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(verbatim: readout.date).foregroundStyle(.ink)
                        value
                    }
                }
                .font(.subheadline.weight(.medium).monospacedDigit())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(FundReturnPresentation.readoutText(readout))
            } else {
                Text(points.isEmpty ? FundReturnMessages.noData : FundReturnMessages.tapHint)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: readoutHeight, alignment: .leading)
        .accessibilityIdentifier("fund.returns.readout")
    }
}
