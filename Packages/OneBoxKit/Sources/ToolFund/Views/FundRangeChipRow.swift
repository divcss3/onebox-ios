import OneBoxDesign
import SwiftUI

/// FundRangeChipRow 是累计收益图下方的一排区间按钮：等分整行，选中项浅底加粗正文色。
struct FundRangeChipRow: View {
    @Binding var selection: FundRange

    var body: some View {
        HStack(spacing: 0) {
            ForEach(FundRange.allCases, id: \.self) { range in
                let selected = selection == range
                Button {
                    selection = range
                } label: {
                    Text(range.title)
                        .font(Typography.caption.weight(selected ? .medium : .regular))
                        .foregroundStyle(selected ? Token.ink : Token.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.sm)
                        .background(selected ? Token.shade.opacity(0.08) : Color.clear, in: .capsule)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.returns.range")
    }
}
