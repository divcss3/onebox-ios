import OneBoxDesign
import SwiftUI

/// WeizhangTabStrip 是页面上「待提交 / 受理中 / 审核通过 / 审核未通过」四个标签：选中的下面一条强调色的线，
/// 标签右上角挂一个数量（没有数量时不画）。字放得很大时四个标签一行放不下，改成一个菜单选择，数量写进文字里。
struct WeizhangTabStrip: View {
    let model: WeizhangPageModel

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var model = model
        Group {
            if typeSize.isAccessibilitySize {
                Picker(WeizhangMessages.tabsLabel, selection: $model.tab) {
                    ForEach(WeizhangPageModel.Tab.allCases, id: \.self) { tab in
                        Text(WeizhangPresentation.menuTitle(tab.title, badge: model.badge(for: tab))).tag(tab)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.tabs.menu")
            } else {
                HStack(spacing: 0) {
                    ForEach(WeizhangPageModel.Tab.allCases, id: \.self) { tab in
                        tabButton(tab, selected: model.tab == tab)
                    }
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Token.line).frame(height: 1)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(WeizhangMessages.tabsLabel)
        .accessibilityIdentifier("weizhang.tabs")
    }

    private func tabButton(_ tab: WeizhangPageModel.Tab, selected: Bool) -> some View {
        Button {
            model.tab = tab
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(tab.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(selected ? Color.ink : Color.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let badge = model.badge(for: tab) {
                        BadgeView(count: badge, isDanger: tab == .failed)
                            .accessibilityIdentifier("weizhang.tab.\(tab.rawValue).badge")
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity)
                Rectangle()
                    .fill(selected ? Token.accent : Color.clear)
                    .frame(height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            WeizhangPresentation.menuTitle(tab.title, badge: model.badge(for: tab))
        )
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("weizhang.tab.\(tab.rawValue)")
    }
}

/// BadgeView 是标签右上角的数量：淡底加同色的字（Token 里没有「实心底上的白字」，所以不照 Web 的实心胶囊画）；
/// 审核未通过的那一个用危险色，让用户一眼看到有被退回的。
private struct BadgeView: View {
    let count: Int
    let isDanger: Bool

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isDanger ? Token.danger : Token.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(
                (isDanger ? Token.danger : Token.accent).opacity(0.12), in: Capsule()
            )
            .accessibilityHidden(true)
    }
}
