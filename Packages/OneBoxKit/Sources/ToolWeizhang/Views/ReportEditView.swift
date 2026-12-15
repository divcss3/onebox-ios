import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ReportEditView 改一条已保存举报的表单，对应 Web 编辑举报的弹层：只有七个字段与地图，没有视频与截图。
struct ReportEditView: View {
    @Bindable var model: ReportEditModel
    let meta: WeizhangMeta
    let map: MapPickerModel
    let onManageAddresses: () -> Void
    let onPickRemark: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PageScaffold(spacing: Spacing.lg) {
                if let failure = model.failure {
                    Text(failure)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("weizhang.edit.failure")
                }
                locationSection
                formSection
                footer
            }
            .navigationTitle(WeizhangMessages.editReportTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.cancel) { dismiss() }
                        .accessibilityIdentifier("weizhang.edit.cancel")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.edit")
        .onChange(of: model.place?.gcj02) { _, point in map.pointChanged(to: point) }
        .onChange(of: model.locating) { _, busy in map.busyChanged(to: busy) }
    }

    private var locationSection: some View {
        GroupedSection(WeizhangMessages.locationTitle) {
            MapLocationSection(place: model.place, locating: model.locating, map: map, ready: meta.mapReady)
                .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.edit.location")
    }

    private var formSection: some View {
        GroupedSection(WeizhangMessages.reportInfoTitle) {
            editFields
                .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.edit.form")
    }

    @ViewBuilder
    private var editFields: some View {
        let errors = model.visibleErrors
        VStack(alignment: .leading, spacing: Spacing.lg) {
            OneBoxTextField(
                WeizhangMessages.fieldIllegalTime, text: $model.form.illegalTime,
                placeholder: WeizhangMessages.illegalTimePlaceholder, error: errors[.illegalTime],
                keyboard: .numbersAndPunctuation, identifier: "weizhang.form.illegalTime")
            FormSelect(
                label: WeizhangMessages.fieldReportType, selection: $model.form.reportType,
                options: meta.reportTypes.map { .init(value: $0.value, label: $0.label) },
                identifier: "weizhang.form.reportType")
            OneBoxTextField(
                WeizhangMessages.fieldCarNum, text: $model.form.carNum,
                hint: WeizhangMessages.plateHint, error: errors[.carNum], identifier: "weizhang.form.carNum")
            FormSelect(
                label: WeizhangMessages.fieldCarType, selection: $model.form.carType,
                options: meta.carTypes.map { .init(value: $0.code, label: $0.label) },
                identifier: "weizhang.form.carType")
            OneBoxTextArea(
                WeizhangMessages.fieldIllegalAddr, text: $model.form.illegalAddr, error: errors[.illegalAddr], rows: 2,
                maxLength: ReportEditorModel.maxAddressCharacters, singleLine: true,
                identifier: "weizhang.form.illegalAddr"
            ) {
                OneBoxButton(
                    WeizhangMessages.usual, systemImage: "text.badge.plus", variant: .plain, size: .small,
                    action: onManageAddresses
                )
                .accessibilityLabel(WeizhangMessages.manageAddresses)
                .accessibilityIdentifier("weizhang.form.illegalAddr.usual")
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                OneBoxTextArea(
                    WeizhangMessages.fieldLocateAddr, text: $model.form.locateAddr, rows: 2,
                    maxLength: ReportEditorModel.maxAddressCharacters, singleLine: true,
                    identifier: "weizhang.form.locateAddr")
                OneBoxButton(
                    WeizhangMessages.relocate, systemImage: "location", variant: .plain, size: .small,
                    isLoading: model.locating
                ) {
                    Task { await model.relocateFromCoordinates() }
                }
                .disabled(model.place == nil)
                .accessibilityIdentifier("weizhang.edit.relocate")
            }
            OneBoxTextArea(
                WeizhangMessages.fieldDescription, text: $model.form.description,
                hint: WeizhangMessages.descriptionCount(
                    ReportEditorModel.runeCount(model.form.description),
                    max: ReportEditorModel.maxDescriptionCharacters
                ),
                error: errors[.description], rows: 3, maxLength: ReportEditorModel.maxDescriptionCharacters,
                identifier: "weizhang.form.description"
            ) {
                OneBoxButton(
                    WeizhangMessages.usual, systemImage: "checklist", variant: .plain, size: .small,
                    action: onPickRemark
                )
                .accessibilityLabel(WeizhangMessages.pickRemark)
                .accessibilityIdentifier("weizhang.form.description.usual")
            }
        }
        .disabled(model.saving)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            let problems = model.problems
            if !problems.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(WeizhangMessages.problemsTitle)
                        .font(Typography.rowDetail.weight(.medium))
                        .foregroundStyle(.danger)
                    ForEach(problems, id: \.self) { problem in
                        Text(problem)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.edit.problems")
            }
            OneBoxButton(WeizhangMessages.saveChanges, isLoading: model.saving, fullWidth: true) {
                Task {
                    if await model.submit() { dismiss() }
                }
            }
            .accessibilityIdentifier("weizhang.edit.save")
            OneBoxButton(WeizhangMessages.cancel, variant: .plain, fullWidth: true) {
                dismiss()
            }
            .accessibilityIdentifier("weizhang.edit.cancelBottom")
        }
    }
}
