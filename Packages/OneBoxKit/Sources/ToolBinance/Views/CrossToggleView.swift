import OneBoxDesign
import SwiftUI

/// CrossToggleView 是 K 线图下面的「订阅金叉死叉」开关，对应 Web 的 `CrossAlert.vue`：
/// 开关订阅的是图此刻看的那个周期；订阅着别的周期时，开关是关的，打开它就改订这个周期。开关下面没有说明文字。
struct CrossToggleView: View {
    let chart: BinanceChartModel
    let cross: BinanceCrossModel

    var body: some View {
        let interval = chart.interval
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // 绑定的取值与点下去的改动要在同一刻生效（`save` 同步改好订阅的样子），开关才不会先弹回去再动。
            Toggle(
                isOn: Binding(
                    get: { cross.isOn(for: interval) },
                    set: { on in cross.save(on ? interval.rawValue : "") })
            ) {
                Text(BinanceMessages.crossLabel(interval.label))
                    .foregroundStyle(.ink)
            }
            .disabled(cross.isBusy)
            .accessibilityIdentifier("binance.cross.switch")
            if !cross.failure.isEmpty {
                Text(cross.failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("binance.cross.failure")
            }
        }
    }
}
