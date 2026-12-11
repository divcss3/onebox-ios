import OneBoxCore
import OneBoxDesign
import SwiftUI

/// UsageCardView 是用电量一卡：口径（按日、按月）、按日时翻月份、合计与柱图。
/// 图的高度固定，加载中、没数据、有数据三种状态下页面都不会跳动；与上面的功率曲线一样高。
struct UsageCardView: View {
    let model: MeterViewModel

    /// selection 是点中的那一根柱子；换了月份或口径，柱子换了一批，选择就取消。
    @State private var selection: Int?

    private var by: Binding<UsageBy> {
        Binding(get: { model.by }, set: { model.selectBy($0) })
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                SegmentedChoice(
                    label: MeterMessages.usageByLabel, options: UsageBy.allCases, selection: by,
                    title: { $0 == .day ? MeterMessages.byDay : MeterMessages.byMonth },
                    identifier: "monitor.meter.usage.by")
                scopeRow
                if !model.usageFailure.isEmpty {
                    Text(MeterMessages.retryNote(model.usageFailure))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("monitor.meter.usage.failure")
                }
                plot
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.meter.usage")
        .onChange(of: model.bars) { selection = nil }
        .haptic(.selection, trigger: model.shownMonth)
        // 换月份时选择被清掉不再震一次：只有选中了一根柱子才给触觉。
        .haptic(trigger: selection) { _, new in new == nil ? nil : .selection }
    }

    /// header 是卡片标题；点中某一根柱子时右边写出它的日期与读数（没有记录的写破折号）。
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(MeterMessages.usageTitle)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if let bars = model.bars, let selection, bars.titles.indices.contains(selection) {
                let value = bars.data[selection].map { Electricity.formatKWh($0) } ?? Format.noFigure
                Text(verbatim: "\(bars.titles[selection]) · \(value)")
                    .font(Typography.caption.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("monitor.meter.usage.selection")
            }
        }
    }

    /// scopeRow 是口径说明与合计：按日是翻月份的两个箭头夹着月份，按月是固定的「最近 12 个月」。放不下时合计换到下一行。
    private var scopeRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.md) {
                scope
                Spacer(minLength: Spacing.sm)
                total
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                scope
                total
            }
        }
    }

    @ViewBuilder private var scope: some View {
        if model.by == .day {
            HStack(spacing: 0) {
                monthButton(
                    symbol: "chevron.left", label: MeterMessages.previousMonth, enabled: model.canGoToPreviousMonth,
                    delta: -1, identifier: "monitor.meter.usage.previous")
                Text(Electricity.formatMonth(model.shownMonth))
                    .font(Typography.rowDetail.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .frame(minWidth: 112)
                    .accessibilityIdentifier("monitor.meter.usage.month")
                monthButton(
                    symbol: "chevron.right", label: MeterMessages.nextMonth, enabled: model.canGoToNextMonth,
                    delta: 1, identifier: "monitor.meter.usage.next")
            }
        } else {
            Text(MeterMessages.lastTwelveMonths)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
    }

    private var total: some View {
        Text(MeterMessages.total(model.bars.map { Electricity.formatKWh($0.total) } ?? Format.noFigure))
            .font(Typography.rowDetail.monospacedDigit())
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("monitor.meter.usage.total")
    }

    private func monthButton(symbol: String, label: String, enabled: Bool, delta: Int, identifier: String)
        -> some View
    {
        Button {
            model.stepMonth(delta)
        } label: {
            Image(systemName: symbol)
                .font(Typography.rowDetail.weight(.semibold))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Token.accent : Token.inkMuted)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var plot: some View {
        if let bars = model.bars {
            if bars.hasData {
                BarChartView(
                    labels: bars.labels, values: bars.data, highlight: bars.highlight,
                    axis: ChartAxis.automatic(peak: bars.data.compactMap { $0 }.max() ?? 0),
                    format: { Electricity.formatKWh($0) },
                    summary: MeterMessages.barSummary(scope: scopeText, total: Electricity.formatKWh(bars.total)),
                    identifier: "monitor.meter.usage.chart", selection: $selection)
            } else {
                ChartPlaceholder(MonitorMessages.noData, identifier: "monitor.meter.usage.empty")
            }
        } else if model.usageFailure.isEmpty {
            ChartPlaceholder(LoadMessages.loading, identifier: "monitor.meter.usage.loading")
        } else {
            // 读失败又没有旧图可留：失败原因写在上面，这里只留一块同样高的空白，页面不跳。
            ChartPlaceholder(MonitorMessages.noData, identifier: "monitor.meter.usage.empty")
        }
    }

    /// scopeText 是柱图读屏描述里的范围：「2026 年 12 月每天」「最近 12 个月每月」。
    private var scopeText: String {
        model.by == .day
            ? MeterMessages.dailyScope(month: Electricity.formatMonth(model.shownMonth)) : MeterMessages.monthlyScope
    }
}
