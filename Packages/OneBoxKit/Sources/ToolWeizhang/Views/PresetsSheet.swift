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
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(WeizhangMessages.presetsDescription)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                    addCard
                    if let failure = model.failure {
                        Text(failure)
                            .font(.subheadline)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("weizhang.presets.failure")
                    }
                    list
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Token.canvas)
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

    private var addCard: some View {
        @Bindable var model = model
        return OneBoxCard {
            VStack(alignment: .leading, spacing: 12) {
                OneBoxTextField(
                    WeizhangMessages.presetNewLabel, text: $model.draft, maxLength: WeizhangMessages.presetMaxLength,
                    identifier: "weizhang.presets.draft", onSubmit: { add() }
                )
                .disabled(model.adding)
                OneBoxButton(
                    WeizhangMessages.presetAdd, systemImage: "plus", variant: .secondary, size: .small,
                    isLoading: model.adding
                ) { add() }
                .disabled(!model.canAdd)
                .accessibilityIdentifier("weizhang.presets.add")
            }
        }
    }

    private func add() {
        Task { await model.add() }
    }

    // MARK: 列表

    @ViewBuilder
    private var list: some View {
        if model.items.isEmpty {
            EmptyHint(WeizhangMessages.presetsEmpty)
                .accessibilityIdentifier("weizhang.presets.empty")
        } else {
            OneBoxCard(padded: false) {
                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, preset in
                        if index > 0 { Divider() }
                        row(preset)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ preset: WeizhangPreset) -> some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            if model.editingID == preset.id {
                OneBoxTextField(
                    WeizhangMessages.presetEditLabel, text: $model.editDraft,
                    maxLength: WeizhangMessages.presetMaxLength, identifier: "weizhang.presets.editDraft",
                    onSubmit: { saveEdit(preset) }
                )
                .disabled(model.busyID == preset.id)
                HStack(spacing: 8) {
                    OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) { model.cancelEdit() }
                        .disabled(model.busyID == preset.id)
                        .accessibilityIdentifier("weizhang.presets.editCancel")
                    OneBoxButton(
                        WeizhangMessages.save, variant: .primary, size: .small, isLoading: model.busyID == preset.id
                    ) { saveEdit(preset) }
                    .disabled(WeizhangFormat.trimmed(model.editDraft).isEmpty)
                    .accessibilityIdentifier("weizhang.presets.editSave")
                }
            } else {
                Text(preset.address)
                    .font(.body)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("weizhang.preset.\(preset.id).address")
                actions(preset)
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.preset.\(preset.id)")
    }

    private func actions(_ preset: WeizhangPreset) -> some View {
        let confirming = model.confirmingID == preset.id
        let others = model.busyID != 0
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { actionButtons(preset, confirming: confirming, others: others) }
            VStack(alignment: .leading, spacing: 8) { actionButtons(preset, confirming: confirming, others: others) }
        }
    }

    @ViewBuilder
    private func actionButtons(_ preset: WeizhangPreset, confirming: Bool, others: Bool) -> some View {
        OneBoxButton(WeizhangMessages.presetUse, variant: .secondary, size: .small) {
            onUse(preset.address)
            dismiss()
        }
        .disabled(others)
        .accessibilityLabel("\(WeizhangMessages.presetUse) \(preset.address)")
        .accessibilityIdentifier("weizhang.preset.\(preset.id).use")
        if confirming {
            OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) { model.cancelConfirm() }
                .disabled(others)
                .accessibilityIdentifier("weizhang.preset.\(preset.id).cancelDelete")
        } else {
            OneBoxButton(WeizhangMessages.presetEdit, systemImage: "pencil", variant: .plain, size: .small) {
                model.startEdit(preset)
            }
            .disabled(others)
            .accessibilityLabel("\(WeizhangMessages.presetEdit) \(preset.address)")
            .accessibilityIdentifier("weizhang.preset.\(preset.id).edit")
        }
        OneBoxButton(
            confirming ? WeizhangMessages.confirmDelete : WeizhangMessages.delete,
            systemImage: confirming ? nil : "trash", variant: confirming ? .dangerSolid : .plain, size: .small,
            isLoading: model.busyID == preset.id
        ) { remove(preset) }
        .disabled(others)
        .accessibilityLabel(
            "\(confirming ? WeizhangMessages.confirmDelete : WeizhangMessages.delete) \(preset.address)"
        )
        .accessibilityIdentifier("weizhang.preset.\(preset.id).delete")
    }

    private func saveEdit(_ preset: WeizhangPreset) {
        Task { await model.saveEdit(preset) }
    }

    private func remove(_ preset: WeizhangPreset) {
        Task { await model.remove(preset) }
    }
}
