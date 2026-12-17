import OneBoxDesign
import SwiftUI

/// PlacesYearBar 是照片列表标题栏下面的年份按钮：一排小的液态玻璃胶囊，第一个是「全部」，后面是年份（新的在前），选中的那个是实心强调色。
/// 年份多得一屏放不下时可以横向滑。只有列表里的条目跨了不止一个年份才显示（`PlacesYears.offersFilter`）。
struct PlacesYearBar: View {
    let years: [Int]
    /// selected 是选中的年份，nil 是「全部」。
    let selected: Int?
    let onSelect: (Int?) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            GlassGroup(spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm) {
                    chip(PlacesCopy.yearAll, label: PlacesCopy.yearAll, year: nil, identifier: "all")
                    ForEach(years, id: \.self) { year in
                        chip(String(year), label: PlacesCopy.yearLabel(year), year: year, identifier: String(year))
                    }
                }
                .padding(.horizontal, Spacing.lg)
            }
        }
        .scrollIndicators(.hidden)
        .haptic(.selection, trigger: selected)
        .accessibilityLabel(PlacesCopy.yearsBar)
        .accessibilityIdentifier("places.years")
    }

    private func chip(_ title: String, label: String, year: Int?, identifier: String) -> some View {
        let isSelected = year == selected
        return OneBoxButton(title, variant: isSelected ? .primary : .secondary, size: .small) { onSelect(year) }
            .accessibilityLabel(label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("places.year.\(identifier)")
    }
}
