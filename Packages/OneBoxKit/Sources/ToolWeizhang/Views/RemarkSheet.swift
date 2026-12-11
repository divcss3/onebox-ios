import OneBoxDesign
import SwiftUI

/// RemarkSheet 是「常用备注」弹层：按组摆着交警系统里写举报备注的惯用语，点一条就整句交给调用方（补充描述）并关掉弹层。
struct RemarkSheet: View {
    /// onPick 把选中的整句备注交给调用方：补充描述里原来写的内容会被它替换。
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PageScaffold(spacing: Spacing.lg) {
                Text(WeizhangMessages.remarksDescription)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
                ForEach(Array(WeizhangRemarks.groups.enumerated()), id: \.element.id) { groupIndex, group in
                    section(group, groupIndex: groupIndex)
                }
            }
            .navigationTitle(WeizhangMessages.remarksTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.remarks.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.remarks")
    }

    private func section(_ group: WeizhangRemarkGroup, groupIndex: Int) -> some View {
        GroupedSection(group.title) {
            ForEach(Array(group.items.enumerated()), id: \.offset) { itemIndex, item in
                Button {
                    onPick(item)
                    dismiss()
                } label: {
                    Text(item)
                        .font(Typography.rowTitle)
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, Spacing.lg)
                        .padding(.vertical, Spacing.md)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                }
                .buttonStyle(.groupedRow)
                .accessibilityIdentifier("weizhang.remark.\(groupIndex).\(itemIndex)")
            }
        }
    }
}
