import OneBoxDesign
import SwiftUI

/// GroupPageView 是一组设置的详情页：顶部的说明，然后依次是账户余额（有的话）、各个设置项、发送测试（有的话），各占一张分组卡片。
/// 内容跟着视图模型走：保存之后换回来的新状态直接显示在这里；页面开着时这一组被服务器去掉了，就说明一句并让人退回去。
struct GroupPageView: View {
    let model: SystemViewModel
    let id: String

    var body: some View {
        PageScaffold {
            if let group = model.group(id: id) {
                GroupBody(group: group)
            } else {
                EmptyState(systemImage: "exclamationmark.circle", title: SystemMessages.groupGone)
                    .accessibilityIdentifier("system.groupGone")
            }
        }
        .navigationTitle(model.group(id: id)?.group.title ?? "")
        .toolbarTitleDisplayMode(.inline)
        // 余额与候选项是向第三方现查的，走进这一组才查，查一次（见 `SettingGroupModel`）。
        .onAppear { model.group(id: id)?.start() }
    }
}

/// GroupBody 是一组设置的内容。
private struct GroupBody: View {
    let group: SettingGroupModel

    var body: some View {
        if !group.group.description.isEmpty {
            Text(group.group.description)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.lg)
                .accessibilityIdentifier("system.group.description")
        }
        if let balance = group.balance {
            BalanceView(model: balance)
        }
        GroupedSection {
            ForEach(group.fields, id: \.id) { field in
                SettingFieldView(field: field)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.group.\(group.id)")
        if let test = group.test {
            GroupTestView(model: test)
        }
    }
}
