import OneBoxDesign
import SwiftUI

/// PlacesMonthBar 是年份按钮下面的月份按钮：选了某一年之后，这一年里出现过不止一个月份才显示。
/// 样子与 `PlacesYearBar` 一致：第一个是「全年」，后面是月份（新的在前），选中的那个是实心强调色。
struct PlacesMonthBar: View {
    let months: [Int]
    /// selected 是选中的月份，nil 是「全年」。
    let selected: Int?
    let onSelect: (Int?) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            GlassGroup(spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm) {
                    chip(PlacesCopy.monthAll, label: PlacesCopy.monthAll, month: nil, identifier: "all")
                    ForEach(months, id: \.self) { month in
                        chip(
                            PlacesCopy.monthTitle(month), label: PlacesCopy.monthLabel(month), month: month,
                            identifier: String(month))
                    }
                }
                .padding(.horizontal, Spacing.lg)
            }
        }
        .scrollIndicators(.hidden)
        .haptic(.selection, trigger: selected)
        .accessibilityLabel(PlacesCopy.monthsBar)
        .accessibilityIdentifier("places.months")
    }

    private func chip(_ title: String, label: String, month: Int?, identifier: String) -> some View {
        let isSelected = month == selected
        return OneBoxButton(title, variant: isSelected ? .primary : .secondary, size: .small) { onSelect(month) }
            .accessibilityLabel(label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("places.month.\(identifier)")
    }
}
