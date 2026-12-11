import OneBoxDesign
import SwiftUI

/// FormSelect 是一个下拉选择，对应 Web 的 `AppleSelect`：标签在上，框里是当前选的那一项，点开是系统菜单，错误写在框下面。
/// 外观与 `OneBoxTextField` 的框一致（实色底、`inkMuted` 的边、出错变红），整个框都能点。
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
    @Environment(\.displayScale) private var displayScale

    /// current 是框里写的字：选中的值不在选项里（服务器改了名单）时空着，不编一个名字。
    private var current: String {
        options.first { $0.value == selection }?.label ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.ink)
            Menu {
                Picker(label, selection: $selection) {
                    ForEach(options) { option in
                        Text(option.label).tag(option.value)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(current)
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                .background(
                    isEnabled ? Token.surface : Token.shade.opacity(0.04), in: .rect(cornerRadius: Radius.control)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(Token.inkMuted, lineWidth: max(1 / displayScale, 1))
                }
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
