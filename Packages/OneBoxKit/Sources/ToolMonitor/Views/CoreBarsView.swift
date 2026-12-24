import OneBoxDesign
import SwiftUI

/// CoreBarsView 是 CPU 图下面每个核心的使用率，对应 Web 的 `CoreBars.vue`。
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
            Grid(alignment: .leading, horizontalSpacing: Spacing.sm, verticalSpacing: Spacing.sm) {
                ForEach(Array(cpu.perCore.enumerated()), id: \.offset) { index, usage in
                    GridRow {
                        Text(MonitorMessages.core(index))
                            .foregroundStyle(.inkSoft)
                            .lineLimit(1)
                        UsageBarView(percent: usage, label: MonitorMessages.coreUsage(index))
                            .frame(maxWidth: .infinity)
                        Text(MonitorFormat.percent(usage))
                            .monospacedDigit()
                            .foregroundStyle(.ink)
                            .gridColumnAlignment(.trailing)
                            .lineLimit(1)
                    }
                    .font(Typography.rowDetail)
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
