import OneBoxDesign
import SwiftUI

/// StepSliderView 是带「减一格 / 加一格」按钮的滑块：手指很难在滑块上精确停在 0.1 张或 0.2 美元的某一格，
/// 两侧的按钮一次动一格，滑块用来大幅度地挪。
/// iOS 独有：Web 的滑块靠键盘方向键一格一格地动，手机上没有，所以多这两个按钮。
/// 值怎么收进网格、有没有动过，由调用方给的 `Binding` 的写入端决定；这里只管把「现在的值 ± 一格」交给它。
struct StepSliderView: View {
    let identifier: String
    /// label 说明这个滑块动的是什么；valueText 是读屏软件读出的当前值（不给就读百分比，那样对数量与价格毫无意义）。
    let label: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    @Environment(\.isEnabled) private var isEnabled

    /// hasSpan 为假时只有一个值可选：滑块没有可拖的范围，两个按钮也都不能按。
    private var hasSpan: Bool { range.lowerBound < range.upperBound }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            stepButton(systemImage: "minus", title: BinanceMessages.stepDown, key: "down", delta: -step)
            if hasSpan {
                Slider(value: $value, in: range, step: step)
                    .accessibilityLabel(label)
                    .accessibilityValue(valueText)
                    .accessibilityIdentifier("\(identifier).slider")
            } else {
                // 区间的两头一样宽时系统的滑块没法画：放一个停在头上、不能拖的。
                Slider(value: .constant(range.lowerBound), in: range.lowerBound...(range.lowerBound + step))
                    .disabled(true)
                    .accessibilityLabel(label)
                    .accessibilityValue(valueText)
                    .accessibilityIdentifier("\(identifier).slider")
            }
            stepButton(systemImage: "plus", title: BinanceMessages.stepUp, key: "up", delta: step)
        }
        // 挪动一格给一下选择触觉：数量与价格是离散的格子，手指在滑块上拖过一格、点一下加减也一样。
        .haptic(.selection, trigger: value)
    }

    /// stepButton 是一个一次动一格的按钮；已经到头了就不能按。按钮的点击范围撑到 44 点。
    private func stepButton(systemImage: String, title: String, key: String, delta: Double) -> some View {
        let target = value + delta
        // 半格的余量吸收浮点误差：值停在上下限上时再往外一格一定超出范围。
        let canStep = hasSpan && target >= range.lowerBound - step / 2 && target <= range.upperBound + step / 2
        return Button {
            value = target
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Token.link)
        .opacity(isEnabled && canStep ? 1 : 0.4)
        .disabled(!canStep)
        .accessibilityLabel(title)
        .accessibilityIdentifier("\(identifier).\(key)")
    }
}
