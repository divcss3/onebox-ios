import OneBoxDesign
import SwiftUI

/// GaugeBarView 是持仓卡片上横贯整张卡片的盈亏进度条：盈利红、亏损绿，旁白读出一句完整的话（离止盈目标走了多远，或亏掉了多少保证金）。
struct GaugeBarView: View {
    let gauge: BinanceGauge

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
            .accessibilityLabel(BinanceMessages.gaugeLabel)
            .accessibilityValue(gauge.text)
    }
}
