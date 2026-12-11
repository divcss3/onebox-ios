import OneBoxDesign
import SwiftUI

/// CoreBarsView 是 CPU 图下面每个核心的使用率，对应 Web 的 `CoreBars.vue`。
/// 默认收起：核心多的机器这里能有几十行，平均值已经放在折叠行上，要看每个核心再展开。
struct CoreBarsView: View {
    let model: MonitorViewModel

    var body: some View {
        if let cpu = model.snapshot?.cpu {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Divider()
                DisclosureSection(identifier: "monitor.cores") { _ in
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                            title
                            average(cpu.usage)
                        }
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            title
                            average(cpu.usage)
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
        }
    }

    private var title: some View {
        Text(MonitorMessages.coresTitle)
            .font(Typography.rowDetail.weight(.medium))
            .foregroundStyle(.ink)
    }

    private func average(_ usage: Double) -> some View {
        Text("\(MonitorMessages.coresAverage) \(MonitorFormat.percent(usage))")
            .font(Typography.rowDetail.monospacedDigit())
            .foregroundStyle(.inkSoft)
    }
}
