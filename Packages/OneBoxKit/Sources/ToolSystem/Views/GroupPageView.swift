import OneBoxDesign
import SwiftUI

/// GroupPageView 是一组设置的详情页：紧凑表单卡片、整组保存。
struct GroupPageView: View {
    let model: SystemViewModel
    let id: String
    let context: ToolContext

    var body: some View {
        PageScaffold {
            if id == "vps" {
                VpsPanelView(context: context)
            }
            if let group = model.group(id: id) {
                GroupSettingsFormView(group: group)
            } else {
                EmptyState(systemImage: "exclamationmark.circle", title: SystemMessages.groupGone)
                    .accessibilityIdentifier("system.groupGone")
            }
        }
        .navigationTitle(model.group(id: id)?.group.title ?? "")
        .toolbarTitleDisplayMode(.inline)
        .onAppear { model.group(id: id)?.start() }
    }
}
