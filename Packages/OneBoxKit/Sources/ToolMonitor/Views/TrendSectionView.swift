import OneBoxCore
import OneBoxDesign
import SwiftUI

/// TrendSource 是趋势区要从视图模型读的东西：Linux 与 Windows 的视图模型各有一份同样的曲线状态。
@MainActor
protocol TrendSource: AnyObject {
    var snapshot: Snapshot? { get }
    var hasHistory: Bool { get }
    var range: HistoryRange { get }
    var labels: [String] { get }
    var trends: [TrendData] { get }
    @discardableResult func select(_ next: HistoryRange) -> Task<Void, Never>
}

extension MonitorViewModel: TrendSource {}

/// TrendSectionView 是「趋势详情」：一张卡里切换 CPU、内存、网络、磁盘，图例旁边是时间范围，
/// 下面是随指标变化的补充（各核心、内存三段与交换区、累计流量、磁盘读写与分区）。
/// 它自己读视图模型里的曲线与范围：读数每秒变而曲线只在横轴或点变了才重算，页面骨架重画时这一节不跟着重画。
struct TrendSectionView: View {
    let model: any TrendSource
    @Binding var metric: MetricId
    /// selectedLabel 是点中的那一格的时刻：图例的数值换成那一格的读数，再点同一处取消。
    /// 记时刻而不是格子的序号：实时图每秒向左滑一格，序号不变的话选中的点会悄悄换成另一个时刻。
    @State private var selectedLabel: String?

    private var range: Binding<HistoryRange> {
        Binding(get: { model.range }, set: { model.select($0) })
    }

    var body: some View {
        let spec = Trends.spec(metric)
        let trend = model.trends.first { $0.spec.metric == metric }
        let series = trend?.series ?? spec.series(rows: [])
        let axis = trend?.axis ?? ChartAxis.automatic(peak: 0)
        let labels = model.labels
        let selection = selectedLabel.flatMap { labels.firstIndex(of: $0) }
        let latest = TrendLegend.items(series: series, format: spec.format)
        let items = TrendLegend.items(series: series, format: spec.format, selection: selection)
        let loading = !model.hasHistory
        let empty = model.hasHistory && TrendLegend.isEmpty(series)

        VStack(alignment: .leading, spacing: Spacing.md) {
            GroupedHeader(MonitorMessages.trendSectionTitle)
                .accessibilityIdentifier("monitor.trendsHeader")
            OneBoxCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    SegmentedChoice(
                        label: MonitorMessages.metricLabel, options: MetricId.allCases, selection: $metric,
                        title: \.label, identifier: "monitor.metric")
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: Spacing.md) {
                            ChartLegendView(items: items, prefix: "monitor.trend.")
                            Spacer(minLength: Spacing.sm)
                            rangePicker(compact: true)
                        }
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            ChartLegendView(items: items, prefix: "monitor.trend.")
                            rangePicker(compact: false)
                        }
                    }
                    ChartPlotView(
                        identifier: "monitor.trend.chart", labels: labels, series: series, axis: axis,
                        format: spec.format,
                        summary: TrendLegend.summary(title: spec.title, window: model.range.window, items: latest),
                        loading: loading, empty: empty, selection: selectionBinding(labels))
                    Divider()
                    footer(spec: spec, snapshot: model.snapshot, labels: labels, selection: selection)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.trend.card")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.trends")
        .onChange(of: metric) { _, _ in selectedLabel = nil }
        .onChange(of: model.range) { _, _ in selectedLabel = nil }
    }

    private func rangePicker(compact: Bool) -> some View {
        SegmentedChoice(
            label: MonitorMessages.rangeLabel, options: HistoryRange.allCases, selection: range,
            title: { $0.label }, identifier: "monitor.range", compact: compact)
    }

    private func selectionBinding(_ labels: [String]) -> Binding<Int?> {
        Binding(
            get: { selectedLabel.flatMap { labels.firstIndex(of: $0) } },
            set: { index in
                selectedLabel = index.flatMap { labels.indices.contains($0) ? labels[$0] : nil }
            })
    }

    @ViewBuilder private func footer(
        spec: TrendSpec, snapshot: Snapshot?, labels: [String], selection: Int?
    ) -> some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: Spacing.md) {
                footerLine(spec: spec, snapshot: snapshot)
                if spec.metric == .cpu, !snapshot.cpu.perCore.isEmpty {
                    CoreBarsView(cpu: snapshot.cpu)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.trend.footer")
        }
    }

    @ViewBuilder private func footerLine(spec: TrendSpec, snapshot: Snapshot) -> some View {
        switch spec.metric {
        case .cpu:
            cpuFooter(snapshot.cpu)
        case .mem:
            memoryFooter(snapshot.memory)
        case .net:
            networkFooter(snapshot.network)
        case .disk:
            diskFooter(snapshot.disk, partition: MonitorPresentation.rootPartition(snapshot))
        }
    }

    private func cpuFooter(_ cpu: CpuInfo) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(cpuSummary(cpu))
                Spacer(minLength: Spacing.sm)
                if let temperature = cpu.temperature {
                    Text("\(MonitorMessages.footerTemperature) \(MonitorFormat.temperature(temperature))")
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(cpuSummary(cpu))
                if let temperature = cpu.temperature {
                    Text("\(MonitorMessages.footerTemperature) \(MonitorFormat.temperature(temperature))")
                }
            }
        }
        .font(Typography.rowDetail)
        .monospacedDigit()
        .foregroundStyle(.inkSoft)
    }

    private func networkFooter(_ network: NetworkInfo) -> some View {
        let total =
            "\(MonitorMessages.footerTotalDown) \(Format.size(network.rxTotal)) · \(MonitorMessages.footerUp) \(Format.size(network.txTotal))"
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(total)
                Spacer(minLength: Spacing.sm)
                if let tcp = network.tcpEstablished {
                    Text("\(MonitorMessages.footerTcp) \(tcp)")
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(total)
                if let tcp = network.tcpEstablished {
                    Text("\(MonitorMessages.footerTcp) \(tcp)")
                }
            }
        }
        .font(Typography.rowDetail)
        .monospacedDigit()
        .foregroundStyle(.inkSoft)
    }

    private func diskFooter(_ disk: DiskInfo, partition: Partition?) -> some View {
        let rates = MonitorMessages.footerReadline(
            MonitorFormat.rate(disk.readRate), MonitorFormat.rate(disk.writeRate))
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(rates)
                Spacer(minLength: Spacing.sm)
                if let partition {
                    Text("\(MonitorMessages.footerPartition) \(partition.mount)")
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(rates)
                if let partition {
                    Text("\(MonitorMessages.footerPartition) \(partition.mount)")
                }
            }
        }
        .font(Typography.rowDetail)
        .monospacedDigit()
        .foregroundStyle(.inkSoft)
    }

    private func cpuSummary(_ cpu: CpuInfo) -> String {
        "\(MonitorMessages.footerTotal) \(MonitorFormat.percent(cpu.usage)) · \(MonitorMessages.footerUser) \(MonitorFormat.percent(cpu.user)) · \(MonitorMessages.footerKernel) \(MonitorFormat.percent(cpu.system))"
    }

    private func memoryFooter(_ memory: MemoryInfo) -> some View {
        let swap =
            memory.swapTotal > 0
            ? "\(Format.size(memory.swapUsed)) / \(Format.size(memory.swapTotal))（\(MonitorFormat.percent(memory.swapPercent))）"
            : MonitorMessages.swapOff
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                legendBox(
                    label: MonitorMessages.footerUsed, value: Format.size(memory.used), color: Token.accent,
                    identifier: "monitor.trend.footer.used")
                legendBox(
                    label: MonitorMessages.footerCache, value: Format.size(memory.cache), color: Token.inkMuted,
                    identifier: "monitor.trend.footer.cache")
                legendBox(
                    label: MonitorMessages.footerFree, value: Format.size(memory.free),
                    color: Token.shade.opacity(0.14), identifier: "monitor.trend.footer.free")
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(MonitorMessages.footerSwap)
                    .lineLimit(1)
                Spacer(minLength: Spacing.sm)
                Text(swap)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(1)
                    .accessibilityIdentifier("monitor.trend.footer.swapValue")
            }
            .font(Typography.rowDetail)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
        }
    }

    private func legendBox(label: String, value: String, color: Color, identifier: String) -> some View {
        VStack(spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(label)
            }
            .font(Typography.rowDetail)
            Text(value)
                .font(Typography.rowDetail.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity)
        .background(Token.shade.opacity(0.04), in: .rect(cornerRadius: Radius.thumb))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

extension MonitorMessages {
    /// footerReadline 是磁盘趋势底部的读写速率。
    static func footerReadline(_ read: String, _ write: String) -> String {
        "读取 \(read) · 写入 \(write)"
    }
}
