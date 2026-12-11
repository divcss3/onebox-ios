import OneBoxDesign
import SwiftUI

/// MarksDeviceView 是「设备蓝牙」那一块：连上设备后读出设备里的记录，能上报并清除、刷新、清空、一条条删。
/// 它在「打点记录」弹层的最上面，没有蓝牙能力时（预览）整块不出现。
struct MarksDeviceView: View {
    let model: MarksDeviceModel

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                titleRow
                if model.showsPasscodeField { passcodeField }
                if model.connected { connectedBody } else { idleBody }
                if let text = model.workText {
                    Text(text)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("weizhang.device.work")
                }
                if let notice = model.notice {
                    MarksNoticeView(notice: notice, identifier: "weizhang.device.notice")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.device")
    }

    /// titleRow 在字放得很大时把状态排到标题下面：并排的话「已连接 Weizhang-C5」会被挤成三行。
    @ViewBuilder
    private var titleRow: some View {
        let title = Text(WeizhangMessages.deviceTitle)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
        let status = Text(model.statusText)
            .font(Typography.rowDetail)
            .foregroundStyle(model.connected ? Color.success : Color.inkSoft)
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .accessibilityIdentifier("weizhang.device.status")
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title
                status
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                title
                Spacer(minLength: 0)
                status
            }
        }
    }

    // MARK: 口令

    private var passcodeField: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            OneBoxTextField(
                WeizhangMessages.devicePasscodeLabel, text: $model.draft, hint: WeizhangMessages.devicePasscodeHint,
                identifier: "weizhang.device.passcode", onSubmit: { model.savePasscode() }
            )
            OneBoxButton(WeizhangMessages.save, variant: .primary, size: .small) { model.savePasscode() }
                .disabled(!model.canSavePasscode)
                .accessibilityIdentifier("weizhang.device.savePasscode")
        }
    }

    // MARK: 没连上

    @ViewBuilder
    private var idleBody: some View {
        let connecting = model.phase == .connecting
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm) { idleButtons(connecting: connecting) }
            VStack(alignment: .leading, spacing: Spacing.sm) { idleButtons(connecting: connecting) }
        }
        if !model.passcode.isEmpty, !model.changingPasscode {
            Text(WeizhangMessages.deviceHowTo)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.device.howto")
        }
    }

    @ViewBuilder
    private func idleButtons(connecting: Bool) -> some View {
        OneBoxButton(WeizhangMessages.deviceConnect, isLoading: connecting) {
            Task { await model.connect() }
        }
        .disabled(model.passcode.isEmpty || connecting)
        .accessibilityIdentifier("weizhang.device.connect")
        if connecting {
            OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) { model.cancelConnect() }
                .accessibilityIdentifier("weizhang.device.cancelConnect")
        } else {
            if !model.passcode.isEmpty, !model.changingPasscode {
                OneBoxButton(WeizhangMessages.deviceChangePasscode, variant: .plain, size: .small) {
                    model.changingPasscode = true
                }
                .accessibilityIdentifier("weizhang.device.changePasscode")
            }
            if !model.passcode.isEmpty {
                OneBoxButton(WeizhangMessages.deviceForgetPasscode, variant: .plain, size: .small) {
                    model.forgetPasscode()
                }
                .accessibilityIdentifier("weizhang.device.forgetPasscode")
            }
        }
    }

    // MARK: 连上了

    @ViewBuilder
    private var connectedBody: some View {
        let rows = model.rows
        Text(model.infoText)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("weizhang.device.info")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm) { connectedButtons(rowCount: rows.count) }
            VStack(alignment: .leading, spacing: Spacing.sm) { connectedButtons(rowCount: rows.count) }
        }
        if model.confirmingClear { confirmBar(rowCount: rows.count) }
        if rows.isEmpty {
            EmptyHint(WeizhangMessages.deviceEmpty)
                .accessibilityIdentifier("weizhang.device.empty")
        } else {
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    Divider()
                    deviceRow(row)
                }
            }
        }
    }

    @ViewBuilder
    private func connectedButtons(rowCount: Int) -> some View {
        OneBoxButton(WeizhangMessages.deviceReport, size: .small, isLoading: model.work == .report) {
            Task { await model.report() }
        }
        .disabled(model.working || rowCount == 0)
        .accessibilityIdentifier("weizhang.device.report")
        OneBoxButton(
            WeizhangMessages.deviceRefresh, variant: .secondary, size: .small, isLoading: model.work == .refresh
        ) {
            Task { await model.refresh() }
        }
        .disabled(model.working)
        .accessibilityIdentifier("weizhang.device.refresh")
        if !model.confirmingClear {
            OneBoxButton(WeizhangMessages.deviceClear, variant: .secondary, size: .small) {
                model.confirmingClear = true
            }
            .disabled(model.working || rowCount == 0)
            .accessibilityIdentifier("weizhang.device.clear")
        }
        OneBoxButton(WeizhangMessages.deviceDisconnect, variant: .plain, size: .small) {
            Task { await model.disconnect() }
        }
        .disabled(model.working)
        .accessibilityIdentifier("weizhang.device.disconnect")
    }

    private func confirmBar(rowCount: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(WeizhangMessages.deviceConfirmClear(rowCount))
                .font(Typography.rowDetail)
                .foregroundStyle(.ink)
            HStack(spacing: Spacing.sm) {
                OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) {
                    model.confirmingClear = false
                }
                .accessibilityIdentifier("weizhang.device.clearCancel")
                OneBoxButton(
                    WeizhangMessages.deviceConfirmClearButton(rowCount), variant: .dangerSolid, size: .small
                ) {
                    Task { await model.clearDevice() }
                }
                .disabled(model.working)
                .accessibilityIdentifier("weizhang.device.clearConfirm")
            }
        }
        .padding(Spacing.md)
        .background(Token.danger.opacity(0.04), in: .rect(cornerRadius: Radius.control))
        // 容器的标识要配「包含」：单写标识会盖掉里面两个按钮各自的标识。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.device.confirm")
    }

    /// deviceRow 在字放得很大时把编号排到时间下面、删除按钮排到最后：并排的话时间只剩半行宽，会在日期的连字符处折断。
    @ViewBuilder
    private func deviceRow(_ row: MarksDeviceModel.Row) -> some View {
        let time = MarkTimeText(time: row.time)
            .fontWeight(.medium)
            .foregroundStyle(row.unknown ? Color.warning : Color.ink)
        let number = Text("#\(row.id)").foregroundStyle(.inkSoft)
        let deleteButton = OneBoxButton(WeizhangMessages.deviceDelete, variant: .plain, size: .small) {
            Task { await model.remove(row.id) }
        }
        .disabled(model.working)
        .accessibilityLabel(WeizhangMessages.deviceDeleteLabel(row.id))
        .accessibilityIdentifier("weizhang.device.row.\(row.id).delete")
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    time
                    number
                }
                .font(Typography.rowDetail)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.device.row.\(row.id).time")
                deleteButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.xs)
        } else {
            HStack(spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    time
                    number
                }
                .font(Typography.rowDetail)
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.device.row.\(row.id).time")
                deleteButton
            }
            .padding(.vertical, Spacing.xs)
        }
    }
}
