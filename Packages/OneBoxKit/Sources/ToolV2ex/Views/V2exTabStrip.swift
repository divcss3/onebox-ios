import OneBoxDesign
import SwiftUI

/// V2exTabStrip 是横向滚动的标签栏：标签多到一行放不下时横着滑，与 Web 的 `AppleTabs` 的 `scrollable` 模式对应。
struct V2exTabStrip: View {
    let tabs: [V2exTab]
    let selectedID: String
    let onSelect: (V2exTab) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                ForEach(tabs) { tab in
                    let selected = tab.tabID == selectedID
                    Button {
                        guard !selected else { return }
                        onSelect(tab)
                    } label: {
                        Text(tab.title)
                            .font(Typography.rowTitle.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Token.link : Token.inkSoft)
                            .lineLimit(1)
                            .padding(.horizontal, Spacing.md)
                            .padding(.vertical, Spacing.sm)
                            .background(
                                selected ? Token.accent.opacity(0.14) : Token.shade.opacity(0.05),
                                in: .capsule
                            )
                            .frame(minHeight: Metrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("v2ex.tab.\(tab.tabID)")
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xs)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(.canvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.tabs")
    }
}
