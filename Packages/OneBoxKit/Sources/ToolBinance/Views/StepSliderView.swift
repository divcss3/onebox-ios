import OneBoxDesign
import SwiftUI

/// StepSliderView 是一根按格子走的滑块：数量（0.5 张）、止盈金额（0.5 美元）与止盈价（0.5 美元）都落在固定的格子上，
/// 拖到哪一格由 `step` 决定。滑块两侧没有加减按钮：格子已经够粗，手指拖得到。
/// 值怎么收进网格、有没有动过，由调用方给的 `Binding` 的写入端决定。
struct StepSliderView: View {
    let identifier: String
    /// label 说明这个滑块动的是什么；valueText 是读屏软件读出的当前值（不给就读百分比，那样对数量与价格毫无意义）。
    let label: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    /// hasSpan 为假时只有一个值可选：滑块没有可拖的范围。
    private var hasSpan: Bool { range.lowerBound < range.upperBound }

    var body: some View {
        Group {
            if hasSpan {
                Slider(value: $value, in: range, step: step)
                    // 拇指与阴影会伸出轨道；DisclosureSection 等内容区有 `.clipped()`，两侧留出余量免得被裁切。
                    .padding(.horizontal, 12)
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
        }
        // 挪动一格给一下选择触觉：数量与价格是离散的格子，手指在滑块上拖过一格就是一下。
        .haptic(.selection, trigger: value)
    }
}
