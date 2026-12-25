import OneBoxDesign
import SwiftUI

/// SegmentedChoice 是几个互斥选项的切换器：原生分段控件。换选项时给一下选择触觉。
/// compact 为真时只占自己需要的宽度（时间范围、口径这类放在一行里的小切换）；不传则撑满一行。
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    let identifier: String
    var compact = false

    var body: some View {
        Picker(label, selection: $selection) {
            ForEach(options, id: \.self) { Text(title($0)).tag($0) }
        }
        .pickerStyle(.segmented)
        .controlSize(compact ? ControlSize.small : ControlSize.regular)
        .fixedSize(horizontal: compact, vertical: false)
        .accessibilityIdentifier(identifier)
        .haptic(.selection, trigger: selection)
    }
}
