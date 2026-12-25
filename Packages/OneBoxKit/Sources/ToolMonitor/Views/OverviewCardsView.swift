import OneBoxCore
import OneBoxDesign
import SwiftUI

/// OverviewSectionView 是「核心状态」：CPU、内存、网络、磁盘四张可点的概览卡。
/// 点哪张卡，下面的趋势就切到哪一项。自己读视图模型里的读数，这样每秒一次的刷新只重算这一节。
struct OverviewSectionView: View {
    let model: MonitorViewModel
    @Binding var metric: MetricId

    var body: some View {
        if let snapshot = model.snapshot {
            content(snapshot)
        }
    }

    private func content(_ snapshot: Snapshot) -> some View {
        let cpu = MonitorPresentation.cpu(snapshot)
        let memory = MonitorPresentation.memory(snapshot)
        let network = MonitorPresentation.network(snapshot)
        let disk = MonitorPresentation.disk(snapshot)
        return LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: Spacing.md, alignment: .top),
                GridItem(.flexible(), spacing: Spacing.md, alignment: .top),
            ], spacing: Spacing.md
        ) {
            MetricCardButton(
                identifier: "monitor.card.cpu", selected: metric == .cpu,
                accessibility: cpuAccessibility(cpu)
            ) {
                metric = .cpu
            } content: {
                CpuCardContent(card: cpu)
            }
            MetricCardButton(
                identifier: "monitor.card.memory", selected: metric == .mem,
                accessibility: memoryAccessibility(memory)
            ) {
                metric = .mem
            } content: {
                MemoryCardContent(card: memory)
            }
            MetricCardButton(
                identifier: "monitor.card.network", selected: metric == .net,
                accessibility: networkAccessibility(network)
            ) {
                metric = .net
            } content: {
                NetworkCardContent(card: network)
            }
            MetricCardButton(
                identifier: "monitor.card.disk", selected: metric == .disk,
                accessibility: diskAccessibility(disk)
            ) {
                metric = .disk
            } content: {
                DiskCardContent(card: disk)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.overview")
    }

    private func cpuAccessibility(_ card: CpuCard) -> String {
        var text = "CPU，\(MonitorFormat.percent(card.usage))，\(card.cores)，\(card.load)"
        if let temperature = card.temperature { text += "，温度 \(temperature)" }
        return text
    }

    private func memoryAccessibility(_ card: MemoryCard) -> String {
        "内存，\(MonitorFormat.percent(card.percent))，\(card.ratio)，缓存 \(card.cache)，Swap \(card.swap)"
    }

    private func networkAccessibility(_ card: NetworkCard) -> String {
        var text = "网络，下行 \(card.down)，上行 \(card.up)，累计 \(card.total)"
        if let tcp = card.tcp { text += "，TCP \(tcp)" }
        return text
    }

    private func diskAccessibility(_ card: DiskCard) -> String {
        guard let partition = card.partition else {
            return "磁盘，\(Format.noFigure)，\(MonitorMessages.noPartitions)"
        }
        return
            "磁盘，\(MonitorFormat.percent(partition.percent))，\(MonitorMessages.partitionLabel(partition.mount))，\(card.iops)"
    }
}

/// MetricCardButton 是概览里的一张可点卡片：选中时描一圈强调色，按下是整张卡的高亮。
private struct MetricCardButton<Content: View>: View {
    let identifier: String
    let selected: Bool
    let accessibility: String
    let action: @MainActor () -> Void
    private let content: Content

    init(
        identifier: String, selected: Bool, accessibility: String, action: @escaping @MainActor () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.identifier = identifier
        self.selected = selected
        self.accessibility = accessibility
        self.action = action
        self.content = content()
    }

    var body: some View {
        Button(action: action) {
            content
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.surface, in: .rect(cornerRadius: Radius.card))
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(Token.accent, lineWidth: 2)
                    }
                }
                .contentShape(.rect(cornerRadius: Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .animated(Motion.standard(), value: selected)
    }
}

private struct CardHeader: View {
    let title: String
    let symbol: String
    let pill: String?
    var warning = false

    var body: some View {
        // 宽胶囊（磁盘的「已用 / 总量」）在一行放不下时挪到第二行，不截断也不把字缩小。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.xs) {
                titleRow
                Spacer(minLength: Spacing.xs)
                if let pill { pillView(pill) }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                titleRow
                if let pill { pillView(pill) }
            }
        }
        .foregroundStyle(.inkSoft)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: Spacing.xs) {
            Image(systemName: symbol)
                .font(Typography.cardTitle)
                .accessibilityHidden(true)
            Text(title)
                .font(Typography.cardTitle)
                .lineLimit(1)
        }
    }

    private func pillView(_ pill: String) -> some View {
        Text(pill)
            .font(Typography.caption.weight(.medium))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, 2)
            .background(warning ? Token.warning.opacity(0.12) : Token.shade.opacity(0.05), in: Capsule())
            .foregroundStyle(warning ? Token.warning : Token.ink)
    }
}

private struct CpuCardContent: View {
    let card: CpuCard

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeader(title: MonitorMessages.cardCpu, symbol: "cpu", pill: card.temperature, warning: true)
            Text(MonitorFormat.percent(card.usage))
                .font(Typography.figure)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                UsageBarView(percent: card.usage, label: MonitorMessages.cpuUsage)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(card.cores)
                    Spacer(minLength: Spacing.xs)
                    Text(card.load)
                }
                .font(Typography.rowDetail)
                .monospacedDigit()
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
        }
    }
}

private struct MemoryCardContent: View {
    let card: MemoryCard

    @ScaledMetric(relativeTo: .caption) private var barHeight = 6.0

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeader(title: MonitorMessages.cardMemory, symbol: "memorychip", pill: card.ratio)
            Text(MonitorFormat.percent(card.percent))
                .font(Typography.figure)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                bar
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(MonitorMessages.cacheSize(card.cache))
                    Spacer(minLength: Spacing.xs)
                    Text(MonitorMessages.swapRatio(card.swap))
                }
                .font(Typography.rowDetail)
                .monospacedDigit()
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
        }
    }

    /// 三段之和就是总量：已用在前，缓存接着，剩下的轨道就是空闲。
    private var bar: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                Rectangle().fill(Token.accent)
                    .frame(width: proxy.size.width * UsageTone.clamp(card.usedShare) / 100)
                Rectangle().fill(Token.inkMuted)
                    .frame(width: proxy.size.width * UsageTone.clamp(card.cacheShare) / 100)
            }
        }
        .frame(height: barHeight)
        .background(Token.shade.opacity(0.06))
        .clipShape(Capsule())
    }
}

private struct NetworkCardContent: View {
    let card: NetworkCard

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeader(
                title: MonitorMessages.cardNetwork, symbol: "network",
                pill: card.tcp.map { MonitorMessages.tcpCount($0) })
            VStack(alignment: .leading, spacing: 2) {
                Text("↓ \(card.down)")
                    .foregroundStyle(Token.link)
                Text("↑ \(card.up)")
                    .foregroundStyle(Token.success)
            }
            .font(Typography.rowTitle.weight(.medium).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Text(MonitorMessages.totalTraffic(card.total))
                .font(Typography.rowDetail)
                .monospacedDigit()
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

private struct DiskCardContent: View {
    let card: DiskCard

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeader(title: MonitorMessages.cardDisk, symbol: "internaldrive", pill: card.ratio)
            if let partition = card.partition {
                Text(MonitorFormat.percent(partition.percent))
                    .font(Typography.figure)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    UsageBarView(
                        percent: partition.percent, label: MonitorMessages.usageOf(partition.mount))
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        Text(MonitorMessages.partitionLabel(partition.mount))
                        Spacer(minLength: Spacing.xs)
                        Text(card.iops)
                    }
                    .font(Typography.rowDetail)
                    .monospacedDigit()
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                }
            } else {
                Text(Format.noFigure)
                    .font(Typography.figure)
                    .foregroundStyle(.ink)
                Text(MonitorMessages.noPartitions)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(2)
            }
        }
    }
}
