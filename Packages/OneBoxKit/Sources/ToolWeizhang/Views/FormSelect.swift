import OneBoxDesign
import SwiftUI

/// FormSelect 是一个下拉选择，对应 Web 的 `AppleSelect`：标签在上，框里是当前选的那一项，点开是系统菜单，错误写在框下面。
/// 外观与 `OneBoxTextField` 的框一致（`fieldBox`：圆角淡底），整个框都能点。
struct FormSelect<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let label: String

        var id: Value { value }
    }

    let label: String
    @Binding var selection: Value
    let options: [Option]
    let identifier: String

    @Environment(\.isEnabled) private var isEnabled

    /// current 是框里写的字：选中的值不在选项里（服务器改了名单）时空着，不编一个名字。
    private var current: String {
        options.first { $0.value == selection }?.label ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
            Menu {
                Picker(label, selection: $selection) {
                    ForEach(options) { option in
                        Text(option.label).tag(option.value)
                    }
                }
            } label: {
                HStack(spacing: Spacing.sm) {
                    Text(current)
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(Typography.note)
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fieldBox()
                .contentShape(Rectangle())
            }
            .opacity(isEnabled ? 1 : 0.6)
            .accessibilityLabel(label)
            .accessibilityValue(current)
            .accessibilityIdentifier(identifier)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
