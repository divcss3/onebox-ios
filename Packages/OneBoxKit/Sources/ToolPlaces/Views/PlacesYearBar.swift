import OneBoxDesign
import SwiftUI

/// PlacesYearBar 是照片列表底部悬浮的年份玻璃按钮：第一个是「全部」，后面是年份（新的在前），选中的那个是实心强调色。
/// 年份多得一屏放不下时可以横向滑；放得下时整排居中。只有列表里的条目跨了不止一个年份才显示（`PlacesYears.offersFilter`）。
struct PlacesYearBar: View {
    let years: [Int]
    /// selected 是选中的年份，nil 是「全部」。
    let selected: Int?
    let onSelect: (Int?) -> Void

    /// viewWidth 是这排按钮可用的宽度：按钮排不满时把内容居中，排满了就从左排开、横向滑。
    @State private var viewWidth: CGFloat = 0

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
                // 竖直留一点余量，按下的玻璃按钮鼓出布局框时不会被 ScrollView 的裁切削平。
                .padding(.vertical, Spacing.xs)
                .frame(minWidth: viewWidth, alignment: .center)
            }
        }
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            viewWidth = $0
        }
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
