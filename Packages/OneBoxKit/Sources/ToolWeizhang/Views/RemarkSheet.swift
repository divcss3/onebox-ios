import OneBoxDesign
import SwiftUI

/// RemarkSheet 是「常用备注」弹层：按组摆着交警系统里写举报备注的惯用语，点一条就整句交给调用方（补充描述）并关掉弹层。
struct RemarkSheet: View {
    /// onPick 把选中的整句备注交给调用方：补充描述里原来写的内容会被它替换。
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(WeizhangMessages.remarksDescription)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                    ForEach(Array(WeizhangRemarks.groups.enumerated()), id: \.element.id) { groupIndex, group in
                        section(group, groupIndex: groupIndex)
                    }
                }
                .padding(16)
            }
            .background(Token.canvas)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(group.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.inkSoft)
            OneBoxCard(padded: false) {
                VStack(spacing: 0) {
                    ForEach(Array(group.items.enumerated()), id: \.offset) { itemIndex, item in
                        if itemIndex > 0 { Divider() }
                        Button {
                            onPick(item)
                            dismiss()
                        } label: {
                            Text(item)
                                .font(.body)
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("weizhang.remark.\(groupIndex).\(itemIndex)")
                    }
                }
            }
        }
    }
}
