import OneBoxCore
import OneBoxDesign
import SwiftUI

/// EnvironmentSectionView 是「环境与能耗」：三格摘要（Linux 是实时功率、机箱温湿度；Windows 是实时功率、今日用电、本月用电）常显，
/// 有异常时下面写状态行与失败提示，再一张卡片在「功率 (12h) / 用电统计 / 机箱温湿度」之间切换（Windows 没有机箱温湿度）。
/// 它出现时才开始轮询（页面切走或进后台就暂停），离开页面随之释放。
struct EnvironmentSectionView: View {
    @State private var meter: MeterViewModel
    @State private var caseModel: CaseViewModel
    @State private var tab: EnvironmentTab = .power
    let device: MeterDevice

    init(meterAPI: any MeterAPI, caseAPI: any CaseAPI, device: MeterDevice = .linux) {
        _meter = State(initialValue: MeterViewModel(api: meterAPI, device: device))
        _caseModel = State(initialValue: CaseViewModel(api: caseAPI))
        self.device = device
    }

    private var isWindows: Bool { device == .windows }

    /// shownTab 在 Windows 下不认机箱温湿度这一页：即便状态因视图复用停在它上面也回到功率。
    private var shownTab: EnvironmentTab {
        isWindows && tab == .temp ? .power : tab
    }

    private var tabs: [EnvironmentTab] {
        isWindows ? [.power, .energy] : EnvironmentTab.allCases
    }

    private var tabBinding: Binding<EnvironmentTab> {
        Binding(get: { shownTab }, set: { tab = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            GroupedHeader(MonitorMessages.environmentTitle)
                .accessibilityIdentifier("monitor.envHeader")
            if isWindows {
                windowsSummaryCard(EnvironmentPresentation.windowsSummary(status: meter.status))
            } else {
                summaryCard(
                    EnvironmentPresentation.summary(status: meter.status, caseReading: caseModel.latestReading))
            }
            notes
            failures
            tabCard
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.environment")
        .onToolRunning(
            start: {
                meter.start()
                if !isWindows { caseModel.start() }
            },
            pause: {
                meter.pause()
                if !isWindows { caseModel.pause() }
            },
            resume: {
                meter.resume()
                if !isWindows { caseModel.resume() }
            })
    }

    private func summaryCard(_ summary: EnvironmentSummary) -> some View {
        OneBoxCard(padded: false) {
            HStack(alignment: .top, spacing: 0) {
                SummaryCell(
                    title: MonitorMessages.envRealtimePower, tone: summary.powerTone, value: summary.power,
                    sub: summary.powerSub, identifier: "monitor.env.summary.power")
                verticalDivider
                SummaryCell(
                    title: MonitorMessages.envBoxTemperature, value: summary.temperature,
                    sub: summary.temperatureSub, identifier: "monitor.env.summary.temp")
                verticalDivider
                SummaryCell(
                    title: MonitorMessages.envBoxHumidity, value: summary.humidity,
                    sub: summary.humiditySub, identifier: "monitor.env.summary.humidity")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.env.summaryCard")
    }

    private func windowsSummaryCard(_ summary: WindowsMeterSummary) -> some View {
        OneBoxCard(padded: false) {
            HStack(alignment: .top, spacing: 0) {
                SummaryCell(
                    title: MonitorMessages.envRealtimePower, tone: summary.powerTone, value: summary.power,
                    sub: summary.powerSub, identifier: "monitor.env.summary.power")
                verticalDivider
                SummaryCell(
                    title: WindowsMessages.envTodayUsage, value: summary.today,
                    sub: WindowsMessages.envTodayTotal, identifier: "monitor.env.summary.today")
                verticalDivider
                SummaryCell(
                    title: WindowsMessages.envMonthUsage, value: summary.month,
                    sub: WindowsMessages.envMonthTotal, identifier: "monitor.env.summary.month")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.env.summaryCard")
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Token.line)
            .frame(width: 1)
            .padding(.vertical, Spacing.sm)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var notes: some View {
        if !isWindows, let note = caseModel.note {
            StatusNoteView(note: note, identifier: "monitor.case.note")
        }
        if let note = EnvironmentPresentation.shownMeterNote(meter.status) {
            StatusNoteView(note: note, identifier: "monitor.meter.note")
        }
    }

    @ViewBuilder private var failures: some View {
        if !meter.failure.isEmpty {
            InlineAlert(
                title: meter.status == nil ? MeterMessages.loadFailureTitle : MeterMessages.refreshFailureTitle,
                message: MeterMessages.retryNote(meter.failure)
            ) {
                Task { await meter.refreshStatus() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.meter.failure")
        }
        if !isWindows, !caseModel.failure.isEmpty {
            InlineAlert(
                title: caseModel.hasHistory ? CaseMessages.refreshFailureTitle : CaseMessages.loadFailureTitle,
                message: CaseMessages.retryNote(caseModel.failure)
            ) {
                Task { await caseModel.refresh() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.case.failure")
        }
    }

    private var tabCard: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SegmentedChoice(
                    label: MonitorMessages.envTabLabel, options: tabs, selection: tabBinding,
                    title: \.label, identifier: "monitor.env.tab")
                switch shownTab {
                case .power:
                    EnvironmentPowerTabView(meter: meter)
                case .energy:
                    EnvironmentEnergyTabView(meter: meter)
                case .temp:
                    if !isWindows {
                        EnvironmentTempTabView(model: caseModel)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.env.card")
    }
}

/// SummaryCell 是「环境与能耗」摘要里的一格：小标题（功率那格带色点）、大一点的读数与一行小字。
private struct SummaryCell: View {
    let title: String
    var tone: NoteTone?
    let value: String
    let sub: String
    let identifier: String

    init(title: String, tone: NoteTone? = nil, value: String, sub: String, identifier: String) {
        self.title = title
        self.tone = tone
        self.value = value
        self.sub = sub
        self.identifier = identifier
    }

    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            HStack(alignment: .center, spacing: Spacing.xs) {
                if let tone {
                    Circle()
                        .fill(tone.color)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Text(value)
                .font(Typography.figure)
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(sub)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// EnvironmentPowerTabView 是功率页：实时功率与峰值图例、最近 12 小时的曲线、电压电流与本月用电量。
private struct EnvironmentPowerTabView: View {
    let meter: MeterViewModel
    @State private var selectedLabel: String?

    var body: some View {
        let reading = meter.status?.reading
        let realtime = reading.map { Electricity.formatWatts($0.power) } ?? Format.noFigure
        let peak = meter.powerPeak.map { Electricity.formatWatts($0) } ?? Format.noFigure
        let labels = meter.labels
        let selection = selectedLabel.flatMap { labels.firstIndex(of: $0) }
        let selectedPower = selection.flatMap { index -> Double? in
            guard let series = meter.powerSeries.first, series.values.indices.contains(index) else { return nil }
            return series.values[index]
        }
        let shownPower = selectedPower.map { Electricity.formatWatts($0) } ?? realtime
        let loading = !meter.hasPower && meter.failure.isEmpty
        let empty = !loading && (!meter.hasPower || meter.powerIsEmpty)
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(Token.accent).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(MonitorMessages.envRealtimePower).foregroundStyle(.inkSoft)
                    Text(shownPower)
                        .font(Typography.rowTitle.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                }
                .font(Typography.note)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("monitor.env.power.live")
                Spacer(minLength: Spacing.sm)
                Text(MonitorMessages.envPeakValue(peak))
                    .font(Typography.note.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("monitor.env.power.peak")
            }
            .frame(maxWidth: .infinity)
            ChartPlotView(
                identifier: "monitor.env.power.chart", labels: labels, series: meter.powerSeries,
                axis: meter.powerAxis, format: Electricity.formatWatts,
                summary: EnvironmentPresentation.powerSummary(realtime: realtime, peak: peak),
                loading: loading, empty: empty, selection: selectionBinding(labels))
            Divider()
            powerFooter(reading)
        }
        .onChange(of: meter.labels) { _, _ in
            if let label = selectedLabel, !meter.labels.contains(label) { selectedLabel = nil }
        }
    }

    private func selectionBinding(_ labels: [String]) -> Binding<Int?> {
        Binding(
            get: { selectedLabel.flatMap { labels.firstIndex(of: $0) } },
            set: { index in
                selectedLabel = index.flatMap { labels.indices.contains($0) ? labels[$0] : nil }
            })
    }

    private func powerFooter(_ reading: MeterReading?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(EnvironmentPresentation.electrical(reading))
                    .accessibilityIdentifier("monitor.env.power.electrical")
                Spacer(minLength: Spacing.sm)
                monthText
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(EnvironmentPresentation.electrical(reading))
                    .accessibilityIdentifier("monitor.env.power.electrical")
                monthText
            }
        }
        .font(Typography.caption)
        .monospacedDigit()
        .foregroundStyle(.inkSoft)
    }

    private var monthText: some View {
        Text(MonitorMessages.envMonthValue(EnvironmentPresentation.monthTotal(meter.status)))
            .accessibilityIdentifier("monitor.env.power.month")
    }
}

/// EnvironmentEnergyTabView 是用电统计页：口径切换、按日翻月或按月看十二个月、柱图与合计。
private struct EnvironmentEnergyTabView: View {
    let meter: MeterViewModel
    @State private var selection: Int?

    private var by: Binding<UsageBy> {
        Binding(
            get: { meter.by },
            set: { next in _ = meter.selectBy(next) })
    }

    var body: some View {
        let bars = meter.bars
        let failure = meter.usageFailure
        VStack(alignment: .leading, spacing: Spacing.md) {
            controls
            if !failure.isEmpty {
                Text(MeterMessages.retryNote(failure))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("monitor.env.energy.failure")
            }
            plot(bars, failure: failure)
            if let bars, let selection, bars.titles.indices.contains(selection) {
                let value = bars.data[selection].map { Electricity.formatKWh($0) } ?? Format.noFigure
                Text(verbatim: "\(bars.titles[selection]) · \(value)")
                    .font(Typography.caption.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("monitor.env.energy.selection")
            }
            Divider()
            footer(bars)
        }
        .onChange(of: meter.bars) { _, _ in selection = nil }
        .onChange(of: meter.by) { _, _ in selection = nil }
        .onChange(of: meter.shownMonth) { _, _ in selection = nil }
        .haptic(.selection, trigger: meter.shownMonth)
    }

    private var controls: some View {
        // 按日与按月同一套排法：左侧日期切换或范围说明、右侧紧凑的口径切换，不随宽度换行、也不上下跳。
        HStack(alignment: .center, spacing: Spacing.sm) {
            scope
            Spacer(minLength: Spacing.sm)
            byPicker(compact: true)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var scope: some View {
        if meter.by == .day {
            HStack(spacing: 0) {
                monthButton(
                    symbol: "chevron.left", label: MeterMessages.previousMonth,
                    enabled: meter.canGoToPreviousMonth, delta: -1, identifier: "monitor.env.energy.prev")
                Text(Electricity.formatMonth(meter.shownMonth))
                    .font(Typography.rowDetail.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .frame(minWidth: 96)
                    .accessibilityIdentifier("monitor.env.energy.month")
                monthButton(
                    symbol: "chevron.right", label: MeterMessages.nextMonth,
                    enabled: meter.canGoToNextMonth, delta: 1, identifier: "monitor.env.energy.next")
            }
        } else {
            Text(MeterMessages.lastTwelveMonths)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .accessibilityIdentifier("monitor.env.energy.window")
        }
    }

    private func byPicker(compact: Bool) -> some View {
        SegmentedChoice(
            label: MeterMessages.usageByLabel, options: UsageBy.allCases, selection: by,
            title: { $0 == .day ? MeterMessages.byDay : MeterMessages.byMonth },
            identifier: "monitor.env.energy.by", compact: compact)
    }

    private func monthButton(symbol: String, label: String, enabled: Bool, delta: Int, identifier: String)
        -> some View
    {
        Button {
            _ = meter.stepMonth(delta)
        } label: {
            Image(systemName: symbol)
                .font(Typography.rowTitle.weight(.medium))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Token.accent : Token.inkMuted)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func plot(_ bars: Bars?, failure: String) -> some View {
        if let bars {
            if bars.hasData {
                BarChartView(
                    labels: bars.labels, values: bars.data, highlight: bars.highlight,
                    axis: ChartAxis.automatic(peak: bars.data.compactMap { $0 }.max() ?? 0),
                    format: { Electricity.formatKWh($0) },
                    summary: MeterMessages.barSummary(scope: scopeText, total: Electricity.formatKWh(bars.total)),
                    identifier: "monitor.env.energy.chart", selection: $selection)
            } else {
                ChartPlaceholder(MonitorMessages.noData, identifier: "monitor.env.energy.chart.empty")
            }
        } else if failure.isEmpty {
            ChartPlaceholder(LoadMessages.loading, identifier: "monitor.env.energy.chart.loading")
        } else {
            ChartPlaceholder(MonitorMessages.noData, identifier: "monitor.env.energy.chart.empty")
        }
    }

    private var scopeText: String {
        meter.by == .day
            ? MeterMessages.dailyScope(month: Electricity.formatMonth(meter.shownMonth)) : MeterMessages.monthlyScope
    }

    private func footer(_ bars: Bars?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                caption
                Spacer(minLength: Spacing.sm)
                total(bars)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                caption
                total(bars)
            }
        }
        .font(Typography.caption)
        .monospacedDigit()
        .foregroundStyle(.inkSoft)
    }

    private var caption: some View {
        Text(EnvironmentPresentation.usageCaption(by: meter.by, shownMonth: meter.shownMonth))
            .accessibilityIdentifier("monitor.env.energy.caption")
    }

    private func total(_ bars: Bars?) -> some View {
        Text(MeterMessages.total(bars.map { Electricity.formatKWh($0.total) } ?? Format.noFigure))
            .accessibilityIdentifier("monitor.env.energy.total")
    }
}

/// EnvironmentTempTabView 是机箱温湿度页：温湿度双轴图与 24 小时 / 3 天切换。
private struct EnvironmentTempTabView: View {
    let model: CaseViewModel
    @State private var selectedLabel: String?

    private var range: Binding<CaseRange> {
        Binding(
            get: { model.range },
            set: { next in _ = model.select(next) })
    }

    var body: some View {
        let labels = model.labels
        let selection = selectedLabel.flatMap { labels.firstIndex(of: $0) }
        let summary = EnvironmentPresentation.summary(status: nil, caseReading: model.latestReading)
        let temperatureItems = legendItems(
            model.temperature, format: MonitorFormat.temperature, selection: selection,
            latest: summary.temperature)
        let humidityItems = legendItems(
            model.humidity, format: MonitorFormat.percent, selection: selection, latest: summary.humidity)
        let series = model.temperature + model.humidity
        let loading = !model.hasHistory && model.failure.isEmpty
        let empty = !loading && (!model.hasHistory || TrendLegend.isEmpty(series))
        VStack(alignment: .leading, spacing: Spacing.md) {
            // 固定一行：图例在左、范围在右。切范围时读数从占位换成真实值也不换排法，卡片高度不动。
            HStack(alignment: .center, spacing: Spacing.sm) {
                ChartLegendView(
                    items: temperatureItems + humidityItems, prefix: "monitor.env.temp.", spacing: Spacing.sm)
                Spacer(minLength: Spacing.sm)
                rangePicker(compact: true)
            }
            .frame(maxWidth: .infinity)
            ChartPlotView(
                identifier: "monitor.env.temp.chart", labels: labels, series: series, axis: model.temperatureAxis,
                rightAxis: model.humidityAxis, rightFormat: { MonitorFormat.percent($0) },
                format: { MonitorFormat.temperature($0) },
                summary: EnvironmentPresentation.tempSummary(
                    temperature: summary.temperature, humidity: summary.humidity),
                loading: loading, empty: empty, selection: selectionBinding(labels))
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(MonitorMessages.envTempSensorFooter)
                Spacer(minLength: Spacing.sm)
                Text(MonitorMessages.envTempAxisFooter)
            }
            .font(Typography.caption)
            .foregroundStyle(.inkSoft)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("monitor.env.temp.footer")
        }
        .onChange(of: model.range) { _, _ in selectedLabel = nil }
    }

    /// legendItems 没选中时写此刻的读数（与 Web 一致），选中某一格时写那一格的曲线读数。
    private func legendItems(
        _ series: [ChartSeries], format: (Double) -> String, selection: Int?, latest: String
    ) -> [LegendItem] {
        let items = TrendLegend.items(series: series, format: format, selection: selection)
        guard selection == nil else { return items }
        return items.map { LegendItem(id: $0.id, label: $0.label, color: $0.color, value: latest) }
    }

    private func rangePicker(compact: Bool) -> some View {
        SegmentedChoice(
            label: MonitorMessages.envTempRangeLabel, options: CaseRange.allCases, selection: range,
            title: CasePresentation.label, identifier: "monitor.env.temp.range", compact: compact)
    }

    private func selectionBinding(_ labels: [String]) -> Binding<Int?> {
        Binding(
            get: { selectedLabel.flatMap { labels.firstIndex(of: $0) } },
            set: { index in
                selectedLabel = index.flatMap { labels.indices.contains($0) ? labels[$0] : nil }
            })
    }
}
