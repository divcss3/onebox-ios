import OneBoxDesign
import SwiftUI

/// CoreBarsView 是 CPU 图下面每个核心的使用率，对应 Web 的 `CoreBars.vue`（这里是两列）。
/// 默认收起：核心多的机器这里能有几十行，平均值已经放在折叠行上，要看每个核心再展开。
struct CoreBarsView: View {
    let cpu: CpuInfo

    var body: some View {
        DisclosureSection(identifier: "monitor.cores") { _ in
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    title
                    average
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    title
                    average
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(Array(stride(from: 0, to: cpu.perCore.count, by: 2)), id: \.self) { start in
                    HStack(alignment: .top, spacing: Spacing.sm) {
                        CoreUsageCell(index: start, usage: cpu.perCore[start])
                        if start + 1 < cpu.perCore.count {
                            CoreUsageCell(index: start + 1, usage: cpu.perCore[start + 1])
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("monitor.cores.list")
        }
    }

    private var title: some View {
        Text(MonitorMessages.coresHeader(cpu.perCore.count))
            .font(Typography.rowDetail.weight(.medium))
            .foregroundStyle(.ink)
    }

    private var average: some View {
        Text(MonitorMessages.coresAverageValue(MonitorFormat.percent(cpu.usage)))
            .font(Typography.rowDetail.monospacedDigit())
            .foregroundStyle(.inkSoft)
    }
}

/// CoreUsageCell 是两列里的一格：上面是核心编号与读数，下面是使用率条。
private struct CoreUsageCell: View {
    let index: Int
    let usage: Double

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(MonitorMessages.core(index))
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                Spacer(minLength: Spacing.xs)
                Text(MonitorFormat.percent(usage))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .lineLimit(1)
            }
            UsageBarView(percent: usage, label: MonitorMessages.coreUsage(index))
        }
        .font(Typography.rowDetail)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
