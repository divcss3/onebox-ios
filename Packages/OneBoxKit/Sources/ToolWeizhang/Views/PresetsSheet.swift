import OneBoxDesign
import SwiftUI

/// PresetsSheet 是「常用违法地址」弹层：新增放在最前面；每一条能「使用」（把地址交给表单并关掉弹层）、编辑、删除（要点两次）。
/// 失败写在弹层里，输入框里的内容留着。
struct PresetsSheet: View {
    let model: PresetsModel
    /// onUse 把选中的地址交给调用方（违法地址输入框）；之后弹层自己关掉。
    let onUse: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PageScaffold(spacing: Spacing.lg) {
                Text(WeizhangMessages.presetsDescription)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
                addSection
                if let failure = model.failure {
                    Text(failure)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .padding(.horizontal, Spacing.lg)
                        .accessibilityIdentifier("weizhang.presets.failure")
                }
                list
            }
            .navigationTitle(WeizhangMessages.presetsTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.presets.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.presets")
    }

    // MARK: 新增

    private var addSection: some View {
        @Bindable var model = model
        return GroupedSection {
            OneBoxTextField(
                WeizhangMessages.presetNewLabel, text: $model.draft, maxLength: WeizhangMessages.presetMaxLength,
                identifier: "weizhang.presets.draft", onSubmit: { add() }
            )
            .disabled(model.adding)
            .padding(Spacing.lg)
            GroupedButtonRow(WeizhangMessages.presetAdd, systemImage: "plus", isLoading: model.adding) { add() }
                .disabled(!model.canAdd)
                .accessibilityIdentifier("weizhang.presets.add")
        }
    }

    private func add() {
        Task { await model.add() }
    }

    // MARK: 列表

    @ViewBuilder
    private var list: some View {
        if model.items.isEmpty {
            EmptyState(systemImage: "mappin.and.ellipse", title: WeizhangMessages.presetsEmpty)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("weizhang.presets.empty")
        } else {
            VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach(model.items, id: \.id) { preset in
                    card(preset)
                }
            }
        }
    }

    /// card 是一条常用地址一组：上面是地址（编辑时是输入框），底下通栏的一排操作。
    private func card(_ preset: WeizhangPreset) -> some View {
        @Bindable var model = model
        let editing = model.editingID == preset.id
        return GroupedSection {
            if editing {
                OneBoxTextField(
                    WeizhangMessages.presetEditLabel, text: $model.editDraft,
                    maxLength: WeizhangMessages.presetMaxLength, identifier: "weizhang.presets.editDraft",
                    onSubmit: { saveEdit(preset) }
                )
                .disabled(model.busyID == preset.id)
                .padding(Spacing.lg)
                GroupedActionStrip(editActions(preset))
            } else {
                Text(preset.address)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("weizhang.preset.\(preset.id).address")
                GroupedActionStrip(actions(preset))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.preset.\(preset.id)")
    }

    private func editActions(_ preset: WeizhangPreset) -> [GroupedAction] {
        let busy = model.busyID == preset.id
        return [
            GroupedAction(
                id: "weizhang.presets.editCancel", title: WeizhangMessages.cancel, isEnabled: !busy
            ) { model.cancelEdit() },
            GroupedAction(
                id: "weizhang.presets.editSave", title: WeizhangMessages.save, isEmphasized: true, isLoading: busy,
                isEnabled: !WeizhangFormat.trimmed(model.editDraft).isEmpty
            ) { saveEdit(preset) },
        ]
    }

    private func actions(_ preset: WeizhangPreset) -> [GroupedAction] {
        let confirming = model.confirmingID == preset.id
        let others = model.busyID != 0
        let prefix = "weizhang.preset.\(preset.id)"
        var list = [
            GroupedAction(
                id: "\(prefix).use", title: WeizhangMessages.presetUse, systemImage: "arrow.down.doc",
                isEnabled: !others, accessibilityLabel: "\(WeizhangMessages.presetUse) \(preset.address)"
            ) {
                onUse(preset.address)
                dismiss()
            }
        ]
        if confirming {
            list.append(
                GroupedAction(
                    id: "\(prefix).cancelDelete", title: WeizhangMessages.cancel, isEnabled: !others
                ) { model.cancelConfirm() })
        } else {
            list.append(
                GroupedAction(
                    id: "\(prefix).edit", title: WeizhangMessages.presetEdit, systemImage: "pencil",
                    isEnabled: !others, accessibilityLabel: "\(WeizhangMessages.presetEdit) \(preset.address)"
                ) { model.startEdit(preset) })
        }
        let deleteTitle = confirming ? WeizhangMessages.confirmDelete : WeizhangMessages.delete
        list.append(
            GroupedAction(
                id: "\(prefix).delete", title: deleteTitle, systemImage: confirming ? nil : "trash", tone: .danger,
                isEmphasized: confirming, isLoading: model.busyID == preset.id, isEnabled: !others,
                accessibilityLabel: "\(deleteTitle) \(preset.address)"
            ) { remove(preset) })
        return list
    }

    private func saveEdit(_ preset: WeizhangPreset) {
        Task { await model.saveEdit(preset) }
    }

    private func remove(_ preset: WeizhangPreset) {
        Task { await model.remove(preset) }
    }
}
