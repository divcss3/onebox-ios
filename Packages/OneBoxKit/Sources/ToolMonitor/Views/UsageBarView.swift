import OneBoxDesign
import SwiftUI

/// UsageBarView 是使用率条，对应 Web 的 `UsageBar.vue`：0 到 100 的百分比，越界或不是数的值收进这个范围；
/// 到 75% 变橙、到 90% 变红，数值本身永远写在旁边。对读屏软件它是一个带数值的条。
struct UsageBarView: View {
    let percent: Double
    /// label 说明这根条在量什么，给读屏软件用。
    let label: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var height = 8.0

    private var clamped: Double { UsageTone.clamp(percent) }

    var body: some View {
        Capsule()
            .fill(Token.shade.opacity(0.06))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(UsageTone.of(percent).color)
                        .frame(width: proxy.size.width * clamped / 100)
                }
            }
            .clipShape(Capsule())
            .animation(reduceMotion ? nil : Motion.standard(duration: 0.3), value: clamped)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(MonitorFormat.percent(clamped))
    }
}
