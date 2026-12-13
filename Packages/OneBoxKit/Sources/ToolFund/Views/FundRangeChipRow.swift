import OneBoxDesign
import SwiftUI

/// FundRangeChipRow 是累计收益图下方的一排区间按钮，选中项是浅蓝底胶囊加蓝色粗字。
struct FundRangeChipRow: View {
    @Binding var selection: FundRange

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ForEach(FundRange.allCases, id: \.self) { range in
                let selected = selection == range
                Button {
                    selection = range
                } label: {
                    Text(range.title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Token.link : Token.inkSoft)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.xs)
                        .background(selected ? Token.link.opacity(0.12) : Color.clear, in: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.returns.range")
    }
}
