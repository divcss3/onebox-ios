import OneBoxCore
import OneBoxDesign
import SwiftUI

/// OverviewSectionView 是「资源概览」：CPU、内存、网络、磁盘四张卡。自己读视图模型里的读数，
/// 这样每秒一次的刷新只重算它，不连带整个页面。
struct OverviewSectionView: View {
    let model: MonitorViewModel

    var body: some View {
        if let snapshot = model.snapshot {
            // 手机竖着是一列，横着或更宽的屏幕自动排成两列。
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 300), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg
            ) {
                CpuCardView(card: MonitorPresentation.cpu(snapshot))
                MemoryCardView(card: MonitorPresentation.memory(snapshot))
                NetworkCardView(card: MonitorPresentation.network(snapshot))
                DiskCardView(card: MonitorPresentation.disk(snapshot))
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.overview")
        }
    }
}

private struct CpuCardView: View {
    let card: CpuCard

    var body: some View {
        MetricCardView(
            title: MonitorMessages.cardCpu, symbol: "cpu", facts: card.facts, identifier: "monitor.card.cpu"
        ) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(MonitorFormat.percent(card.usage))
                    .figure()
                    .accessibilityIdentifier("monitor.cpu.value")
                Text(card.cores)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                UsageBarView(percent: card.usage, label: MonitorMessages.cpuUsage)
                    .padding(.top, Spacing.xs)
            }
        }
    }
}

private struct MemoryCardView: View {
    let card: MemoryCard

    @ScaledMetric(relativeTo: .caption) private var barHeight = 8.0
    @ScaledMetric(relativeTo: .caption) private var swatch = 8.0

    var body: some View {
        MetricCardView(
            title: MonitorMessages.cardMemory, symbol: "memorychip", facts: card.facts,
            identifier: "monitor.card.memory"
        ) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(MonitorFormat.percent(card.percent))
                    .figure()
                    .accessibilityIdentifier("monitor.memory.value")
                Text(card.caption)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                bar.padding(.top, Spacing.xs)
                legend.padding(.top, Spacing.xs)
            }
        }
    }

    /// 三段之和就是总量：已用在前，缓存接着，剩下的轨道就是空闲。
    private var bar: some View {
        Capsule()
            .fill(Token.shade.opacity(0.06))
            .frame(height: barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        Rectangle().fill(Token.accent)
                            .frame(width: proxy.size.width * UsageTone.clamp(card.usedShare) / 100)
                        Rectangle().fill(Token.inkMuted)
                            .frame(width: proxy.size.width * UsageTone.clamp(card.cacheShare) / 100)
                    }
                }
            }
            .clipShape(Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(card.accessibility)
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) { items }
            VStack(alignment: .leading, spacing: Spacing.xs) { items }
        }
        .font(Typography.caption)
        .foregroundStyle(.inkSoft)
        // 条已经把三项读给读屏软件了，图例只是给看的人对色。
        .accessibilityHidden(true)
    }

    private var items: some View {
        ForEach(card.legend) { item in
            HStack(spacing: Spacing.xs) {
                Circle()
                    .fill(color(of: item.kind))
                    .overlay(Circle().strokeBorder(Token.shade.opacity(0.08), lineWidth: 1))
                    .frame(width: swatch, height: swatch)
                Text("\(item.label) \(item.size)")
            }
        }
    }

    private func color(of kind: MemoryLegendItem.Kind) -> Color {
        switch kind {
        case .used: Token.accent
        case .cache: Token.inkMuted
        case .free: Token.shade.opacity(0.06)
        }
    }
}

private struct NetworkCardView: View {
    let card: NetworkCard

    var body: some View {
        MetricCardView(
            title: MonitorMessages.cardNetwork, symbol: "network", facts: card.facts,
            identifier: "monitor.card.network"
        ) {
            // 上行与下行一起选排法：一行放得下就都并排，放不下就都上下叠，免得一行并排、一行折行。
            ViewThatFits(in: .horizontal) {
                directions(sideBySide: true)
                directions(sideBySide: false)
            }
        }
    }

    private func directions(sideBySide: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            direction(
                MonitorMessages.down, symbol: "arrow.down", value: card.down, identifier: "monitor.network.down",
                sideBySide: sideBySide)
            direction(
                MonitorMessages.up, symbol: "arrow.up", value: card.up, identifier: "monitor.network.up",
                sideBySide: sideBySide)
        }
    }

    private func direction(_ label: String, symbol: String, value: String, identifier: String, sideBySide: Bool)
        -> some View
    {
        Group {
            if sideBySide {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    name(label, symbol: symbol)
                    Spacer(minLength: Spacing.sm)
                    reading(value)
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    name(label, symbol: symbol)
                    reading(value)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 方向与速率合成一句「下行 2.5 MB/s」；标识放在合成之后的元素上，放在里面的文字上会随合成丢掉。
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func name(_ label: String, symbol: String) -> some View {
        Label {
            Text(label)
        } icon: {
            Image(systemName: symbol)
        }
        .font(Typography.rowDetail)
        .foregroundStyle(.inkSoft)
    }

    private func reading(_ value: String) -> some View {
        Text(value)
            .font(Typography.figure)
            .foregroundStyle(.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct DiskCardView: View {
    let card: DiskCard

    var body: some View {
        MetricCardView(
            title: MonitorMessages.cardDisk, symbol: "internaldrive", facts: card.facts,
            identifier: "monitor.card.disk"
        ) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let partition = card.partition {
                    Text(MonitorFormat.percent(partition.percent))
                        .figure()
                        .accessibilityIdentifier("monitor.disk.value")
                    Text(MonitorPresentation.diskCaption(partition))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                    UsageBarView(percent: partition.percent, label: MonitorMessages.usageOf(partition.mount))
                        .padding(.top, Spacing.xs)
                } else {
                    Text(Format.noFigure)
                        .figure()
                        .accessibilityIdentifier("monitor.disk.value")
                    Text(MonitorMessages.noPartitions)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
        }
    }
}
