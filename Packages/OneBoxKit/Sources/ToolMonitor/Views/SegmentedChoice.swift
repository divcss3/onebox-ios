import OneBoxDesign
import SwiftUI

/// SegmentedChoice 是几个互斥选项的切换器：平时是分段控件；分段控件的字号不跟着系统字号放大，
/// 无障碍字号下改成点开的菜单，选项的字能跟着放大。换选项时给一下选择触觉。
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    let identifier: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let picker = Picker(label, selection: $selection) {
            ForEach(options, id: \.self) { Text(title($0)).tag($0) }
        }
        .accessibilityIdentifier(identifier)
        Group {
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
        .haptic(.selection, trigger: selection)
    }
}
