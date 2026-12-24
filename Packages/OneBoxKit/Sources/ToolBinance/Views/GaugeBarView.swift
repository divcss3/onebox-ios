import OneBoxDesign
import SwiftUI

/// GaugeBarView 是卡片上横贯整张卡片的进度条：盈利红、亏损绿，旁白读出一句完整的话（离目标走了多远，或亏损了多少）。
struct GaugeBarView: View {
    let gauge: BinanceGauge
    var label: String = BinanceMessages.gaugeLabel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var height = 8.0

    var body: some View {
        Capsule()
            .fill(Token.shade.opacity(0.06))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(gauge.tone.color)
                        .frame(width: proxy.size.width * gauge.fraction)
                }
            }
            .clipShape(Capsule())
            .animation(reduceMotion ? nil : Motion.standard(duration: 0.3), value: gauge.fraction)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(gauge.text)
    }
}
