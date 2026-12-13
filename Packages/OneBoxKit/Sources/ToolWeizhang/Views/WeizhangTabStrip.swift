import OneBoxDesign
import SwiftUI

/// WeizhangTabStrip 是页面上「待提交 / 受理中 / 通过 / 未通过」四个标签：系统的分段控件，数量写在字后面
/// （没有数量时不写）。分段控件的字号不跟着系统字号放大，无障碍字号下改成点开的菜单。
struct WeizhangTabStrip: View {
    let model: WeizhangPageModel

    @Environment(\.dynamicTypeSize) private var typeSize

    /// badge 与页面模型给的一样，只是待提交的列表还没读回来时不写：那时的 0 只是「还没有」，写出来像是真的一条也没有。
    private func badge(for tab: WeizhangPageModel.Tab) -> Int? {
        if tab == .local, model.reports.phase == .loading { return nil }
        return model.badge(for: tab)
    }

    var body: some View {
        @Bindable var model = model
        let picker = Picker(WeizhangMessages.tabsLabel, selection: $model.tab) {
            ForEach(WeizhangPageModel.Tab.allCases, id: \.self) { tab in
                Text(WeizhangPresentation.menuTitle(tab.title, badge: badge(for: tab)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .tag(tab)
            }
        }
        if typeSize.isAccessibilitySize {
            picker
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.tabs.menu")
        } else {
            picker
                .pickerStyle(.segmented)
                .accessibilityIdentifier("weizhang.tabs")
        }
    }
}
