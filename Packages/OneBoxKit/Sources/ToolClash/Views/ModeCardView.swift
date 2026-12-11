import OneBoxDesign
import SwiftUI

/// ModeCardView 是「运行模式」分组：一个分段控件切换，下面的脚注说明此刻的模式是什么意思（和系统「设置」里一样）。
/// 有操作在进行时整条停用，选中的小圆点不会和实际状态错开。
struct ModeCardView: View {
    let model: ClashViewModel
    let state: ClashState

    @Environment(\.dynamicTypeSize) private var typeSize

    /// selection 在内核处于页面不认识的模式（script）时为 nil：一个都不选，也不让切。
    private var selection: Binding<ClashMode?> {
        Binding(
            get: { model.selectedMode },
            set: { mode in
                guard let mode else { return }
                Task { await model.changeMode(mode.rawValue) }
            })
    }

    private var picker: some View {
        Picker(ClashMessages.modeTitle, selection: selection) {
            ForEach(ClashMode.allCases, id: \.self) { mode in
                Text(mode.label).tag(Optional(mode))
            }
        }
        .disabled(model.isLocked)
        .accessibilityIdentifier("clash.mode")
    }

    var body: some View {
        GroupedSection(ClashMessages.modeTitle, footer: state.modeNote) {
            // 分段控件的字号不跟着系统字号放大，无障碍字号下改成点开的菜单：选项的字能跟着放大。
            Group {
                if typeSize.isAccessibilitySize {
                    picker.pickerStyle(.menu)
                } else {
                    picker.pickerStyle(.segmented)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clash.modeCard")
    }
}
