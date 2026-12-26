import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ReportFormView 是「举报信息」卡片里的七个字段，对应 Web `ReportFields.vue`：
/// 违法时间与类型、车牌号与类型、违法地址、定位地址、补充描述；错误只在点过一次「保存」之后才写在字段下面。
/// 保存的那一刻整张表单锁住，免得改到一半的内容和提交出去的对不上。
struct ReportFormView: View {
    @Bindable var editor: ReportEditorModel
    let meta: WeizhangMeta
    let toasts: ToastCenter
    /// onManageAddresses 与 onPickRemark 打开「常用违法地址」与「常用备注」的弹层。
    let onManageAddresses: @MainActor @Sendable () -> Void
    let onPickRemark: @MainActor @Sendable () -> Void

    var body: some View {
        let errors = editor.visibleErrors
        VStack(alignment: .leading, spacing: Spacing.lg) {
            OneBoxTextField(
                WeizhangMessages.fieldIllegalTime, text: $editor.form.illegalTime,
                placeholder: WeizhangMessages.illegalTimePlaceholder, error: errors[.illegalTime],
                keyboard: .numbersAndPunctuation, identifier: "weizhang.form.illegalTime")
            FormSelect(
                label: WeizhangMessages.fieldReportType, selection: $editor.form.reportType,
                options: meta.reportTypes.map { .init(value: $0.value, label: $0.label) },
                identifier: "weizhang.form.reportType")
            VStack(alignment: .leading, spacing: Spacing.sm) {
                OneBoxTextField(
                    WeizhangMessages.fieldCarNum, text: $editor.form.carNum,
                    hint: editor.plateNote.message.isEmpty ? WeizhangMessages.plateHint : editor.plateNote.message,
                    error: errors[.carNum], identifier: "weizhang.form.carNum")
                PlateImageControls(editor: editor, toasts: toasts)
            }
            FormSelect(
                label: WeizhangMessages.fieldCarType, selection: $editor.form.carType,
                options: meta.carTypes.map { .init(value: $0.code, label: $0.label) },
                identifier: "weizhang.form.carType")
            OneBoxTextArea(
                WeizhangMessages.fieldIllegalAddr, text: $editor.form.illegalAddr, error: errors[.illegalAddr], rows: 2,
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
            OneBoxTextArea(
                WeizhangMessages.fieldLocateAddr, text: $editor.form.locateAddr, rows: 2,
                maxLength: ReportEditorModel.maxAddressCharacters, singleLine: true,
                identifier: "weizhang.form.locateAddr")
            OneBoxTextArea(
                WeizhangMessages.fieldDescription, text: $editor.form.description,
                hint: WeizhangMessages.descriptionCount(
                    ReportEditorModel.runeCount(editor.form.description),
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
        .disabled(editor.saving)
    }
}
