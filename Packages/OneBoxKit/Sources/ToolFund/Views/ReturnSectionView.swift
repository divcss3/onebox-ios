import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ReturnSectionView 是「收益」一块：区间与统计，加两种看法（累计收益曲线、单日盈亏日历）。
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

/// ReturnContentView 是读到曲线之后的内容：区间选择、三项统计、看法选择，以及曲线或日历。
private struct ReturnContentView: View {
    let model: ReturnViewModel
    let history: FundHistory
    let today: String?

    private var range: Binding<FundRange> {
        Binding(get: { model.range }, set: { model.setRange($0) })
    }

    private var mode: Binding<ReturnMode> {
        Binding(get: { model.mode }, set: { model.setMode($0) })
    }

    var body: some View {
        let stats = model.stats(history: history, today: today)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            SegmentedChoice(
                label: FundReturnMessages.rangeLabel, options: FundRange.allCases, selection: range,
                title: { $0.title }, identifier: "fund.returns.range")
            StatsRowView(stats: stats)
            SegmentedChoice(
                label: FundReturnMessages.viewLabel, options: ReturnMode.allCases, selection: mode,
                title: { $0.title }, identifier: "fund.returns.mode")
            switch model.mode {
            case .chart:
                ReturnChartPanel(model: model, points: stats.filtered)
            case .calendar:
                ProfitCalendarView(history: history)
            }
        }
        // 数据换了（净值公布、写操作之后），选中的下标可能落到区间外面。
        .onChange(of: stats.filtered.count) { _, count in model.clamp(count: count) }
        .haptic(.selection, trigger: model.range)
        .haptic(.selection, trigger: model.mode)
    }
}

/// StatsRowView 是区间的三项统计：区间收益、盈亏天数、收益率（成本不是正数时没有这一项）。
/// 放不下并排就上下排。
private struct StatsRowView: View {
    let stats: RangeStats

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) { items }
            VStack(alignment: .leading, spacing: Spacing.sm) { items }
        }
    }

    @ViewBuilder private var items: some View {
        let tone = FundFormat.tone(stats.periodReturn).style
        stat(
            FundReturnMessages.periodReturn, FundReturnPresentation.periodReturn(stats), color: tone,
            identifier: "fund.returns.periodReturn")
        stat(
            FundReturnMessages.winLoss, FundReturnPresentation.winLoss(stats), color: Token.ink,
            identifier: "fund.returns.winLoss")
        if let rate = FundReturnPresentation.rate(stats) {
            stat(FundReturnMessages.rate, rate, color: tone, identifier: "fund.returns.rate")
        }
    }

    private func stat(_ title: String, _ value: String, color: Color, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            Text(verbatim: value)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 合并的标签会用顿号连起来：写明白，读成「区间收益 +12.00」。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityIdentifier(identifier)
    }
}

/// ReturnChartPanel 是曲线一块：上面一行读数（始终占着位置，选中某天才出现的话会把图往下顶），下面是图。
private struct ReturnChartPanel: View {
    let model: ReturnViewModel
    let points: [FundHistoryPoint]

    @ScaledMetric(relativeTo: .subheadline) private var readoutHeight = 20.0

    private var selection: Binding<Int?> {
        Binding(get: { model.selectedIndex }, set: { model.select($0, count: points.count) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            readout
            if !points.isEmpty {
                ReturnChartView(points: points, selection: selection)
            }
        }
    }

    /// readout 是图上面的一行：选中某天写那天的累计收益，没选写一句提示。
    /// 一行放不下（大字号）就折行；选中的读数改成日期在上、数值在下，免得「·」孤零零挂在行尾。
    @ViewBuilder private var readout: some View {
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
