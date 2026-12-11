import OneBoxCore
import OneBoxDesign
import SwiftUI

/// DetailTab 是明细卡里的三个标签。
private enum DetailTab: CaseIterable, Hashable {
    case disk, network, host

    var label: String {
        switch self {
        case .disk: MonitorMessages.tabDisk
        case .network: MonitorMessages.tabNetwork
        case .host: MonitorMessages.tabHost
        }
    }

    var identifier: String {
        switch self {
        case .disk: "disk"
        case .network: "network"
        case .host: "host"
        }
    }
}

/// DetailsSectionView 是「明细」一节：一张带标签的卡（磁盘分区、网络接口、主机硬件），下面是折叠的进程表。
/// 对应 Web 的 `DetailTabs.vue`；手机上放不下一张宽表，表格的每一行改成一个小块，列变成「名称：数值」。
struct DetailsSectionView: View {
    let model: MonitorViewModel
    let processes: any ProcessAPI

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                GroupedHeader(MonitorMessages.detailsTitle)
                    .padding(.horizontal, Spacing.lg)
                DetailTabsCard(model: model)
            }
            ProcessSectionView(api: processes)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.details")
    }
}

private struct DetailTabsCard: View {
    let model: MonitorViewModel

    @State private var tab: DetailTab = .disk

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                SegmentedChoice(
                    label: MonitorMessages.detailsLabel, options: DetailTab.allCases, selection: $tab,
                    title: \.label, identifier: "monitor.details.tabs")
                if let snapshot = model.snapshot {
                    switch tab {
                    case .disk: PartitionListView(rows: MonitorPresentation.partitionRows(snapshot))
                    case .network: InterfaceListView(rows: MonitorPresentation.interfaceRows(snapshot))
                    case .host: HostFactsView(facts: MonitorPresentation.hostFacts(snapshot))
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(MonitorMessages.detailsLabel)
        .accessibilityIdentifier("monitor.detailsCard")
    }
}

private struct PartitionListView: View {
    let rows: [PartitionRow]

    var body: some View {
        if rows.isEmpty {
            EmptyHint(MonitorMessages.noPartitions)
                .accessibilityIdentifier("monitor.partitions.empty")
        } else {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().padding(.vertical, Spacing.md) }
                    PartitionRowView(row: row)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.partitions")
        }
    }
}

private struct PartitionRowView: View {
    let row: PartitionRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    mount
                    Spacer(minLength: Spacing.sm)
                    percent
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    mount
                    percent
                }
            }
            UsageBarView(percent: row.percent, label: MonitorMessages.usageOf(row.mount))
            VStack(spacing: Spacing.xs) {
                FactRowView(label: MonitorMessages.partitionDevice, value: row.device)
                FactRowView(label: MonitorMessages.partitionType, value: row.fstype)
                FactRowView(label: MonitorMessages.partitionUsed, value: row.usage)
                FactRowView(label: MonitorMessages.partitionFree, value: row.free)
                FactRowView(label: MonitorMessages.partitionInode, value: row.inode)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.partition.\(row.mount)")
    }

    private var mount: some View {
        Text(row.mount)
            .font(Typography.rowTitle.weight(.medium))
            .foregroundStyle(.ink)
    }

    private var percent: some View {
        Text(row.percentText)
            .font(Typography.rowTitle.monospacedDigit())
            .foregroundStyle(.ink)
    }
}

private struct InterfaceListView: View {
    let rows: [InterfaceRow]

    var body: some View {
        if rows.isEmpty {
            EmptyHint(MonitorMessages.noInterfaces)
                .accessibilityIdentifier("monitor.interfaces.empty")
        } else {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().padding(.vertical, Spacing.md) }
                    InterfaceRowView(row: row)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.interfaces")
        }
    }
}

private struct InterfaceRowView: View {
    let row: InterfaceRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(row.name)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
                Text(row.countedNote)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
            }
            VStack(spacing: Spacing.xs) {
                FactRowView(label: MonitorMessages.nicStatus, value: row.status)
                addresses
                FactRowView(label: MonitorMessages.nicRate, value: row.rate)
                FactRowView(label: MonitorMessages.factTotals, value: row.totals)
                FactRowView(label: MonitorMessages.nicMacMtu, value: row.macMtu)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.interface.\(row.name)")
    }

    /// 地址一行一个，用等宽字体：IPv6 很长，在任意处断行比整行被截掉好。
    private var addresses: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(MonitorMessages.nicAddresses)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            if row.addresses.isEmpty {
                Text(Format.noFigure)
                    .font(Typography.note)
                    .foregroundStyle(.ink)
            } else {
                ForEach(row.addresses, id: \.self) { address in
                    Text(address)
                        .font(Typography.note.monospaced())
                        .foregroundStyle(.ink)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct HostFactsView: View {
    let facts: [MetricFact]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.element.id) { index, fact in
                if index > 0 { Divider() }
                FactRowView(label: fact.label, value: fact.value)
                    .padding(.vertical, Spacing.md)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.host")
    }
}
