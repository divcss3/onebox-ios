import OneBoxDesign
import SwiftUI

/// GroupPageView 是一组设置的详情页：紧凑表单卡片、整组保存；DeepSeek 用专门版式。
struct GroupPageView: View {
    let model: SystemViewModel
    let id: String

    var body: some View {
        PageScaffold {
            if let group = model.group(id: id) {
                groupContent(group)
            } else {
                EmptyState(systemImage: "exclamationmark.circle", title: SystemMessages.groupGone)
                    .accessibilityIdentifier("system.groupGone")
            }
        }
        .navigationTitle(model.group(id: id)?.group.title ?? "")
        .toolbarTitleDisplayMode(.inline)
        .onAppear { model.group(id: id)?.start() }
    }

    @ViewBuilder
    private func groupContent(_ group: SettingGroupModel) -> some View {
        if group.id == "deepseek" {
            DeepSeekFormView(group: group)
        } else {
            GroupSettingsFormView(group: group)
        }
    }
}
