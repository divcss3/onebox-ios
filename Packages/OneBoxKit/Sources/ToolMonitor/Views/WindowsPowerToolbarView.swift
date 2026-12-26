import OneBoxCore
import OneBoxDesign
import SwiftUI

/// WindowsPowerToolbarView 是导航栏右侧的 Windows 电源入口：点开弹层选择唤醒、重启或关机，
/// 选中后在系统弹窗里确认，确认了才发请求。不依赖读没读到读数，离线时也能发网络唤醒。
struct WindowsPowerToolbarView: View {
    let statusModel: WindowsViewModel
    @Bindable var model: WindowsPowerViewModel
    @State private var open = false

    var body: some View {
        PageAction(
            WindowsMessages.powerButtonLabel, systemImage: "power", isLoading: model.sending != nil
        ) {
            open = true
        }
        .accessibilityHint(WindowsMessages.powerButtonHint)
        .accessibilityIdentifier("monitor.windows.power")
        .sheet(isPresented: $open) {
            WindowsPowerSheet(statusModel: statusModel, model: model)
        }
    }
}

/// WindowsPowerSheet 对应 Web 的「Windows 电源管理」对话框：在线给重启与关闭，离线只给唤醒。
private struct WindowsPowerSheet: View {
    let statusModel: WindowsViewModel
    @Bindable var model: WindowsPowerViewModel
    @Environment(\.dismiss) private var dismiss
    /// asked 是最近一次问的动作：弹窗收起的那一小段时间里 `model.pending` 已经清掉，标题仍要写着它。
    @State private var asked: WindowsPowerAction?

    var body: some View {
        let status = statusModel.status
        let hostname = statusModel.hostname
        let online = status?.online == true
        let hasMAC = WindowsPowerPresentation.hasMAC(status)
        let pending = WindowsPowerPresentation.isPending(status)
        let sending = model.sending != nil

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text(WindowsPowerPresentation.description(status: status, hostname: hostname))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("monitor.windows.power.description")
                    if let text = WindowsPowerPresentation.pendingText(status) {
                        Text(text)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Spacing.md)
                            .padding(.vertical, Spacing.sm)
                            .background(Token.shade.opacity(0.05), in: .rect(cornerRadius: Radius.control))
                            .accessibilityIdentifier("monitor.windows.power.pending")
                    }
                    if online {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            OneBoxButton(
                                WindowsMessages.powerReboot, variant: .secondary,
                                isLoading: model.sending == .reboot, fullWidth: true
                            ) {
                                model.choose(.reboot)
                            }
                            .disabled(sending || pending)
                            .accessibilityIdentifier("monitor.windows.power.reboot")

                            OneBoxButton(
                                WindowsMessages.powerSleep, variant: .secondary,
                                isLoading: model.sending == .sleep, fullWidth: true
                            ) {
                                model.choose(.sleep)
                            }
                            .disabled(sending || pending)
                            .accessibilityIdentifier("monitor.windows.power.sleep")

                            OneBoxButton(
                                WindowsMessages.powerShutdown, variant: .danger,
                                isLoading: model.sending == .shutdown, fullWidth: true
                            ) {
                                model.choose(.shutdown)
                            }
                            .disabled(sending || pending)
                            .accessibilityIdentifier("monitor.windows.power.shutdown")
                        }
                    } else {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            if status != nil, !hasMAC {
                                Text(WindowsMessages.noMac)
                                    .font(Typography.rowDetail)
                                    .foregroundStyle(.inkSoft)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Spacing.md)
                                    .padding(.vertical, Spacing.sm)
                                    .background(Token.warning.opacity(0.08), in: .rect(cornerRadius: Radius.control))
                                    .accessibilityIdentifier("monitor.windows.power.noMac")
                            }
                            OneBoxButton(
                                WindowsMessages.powerWake, variant: .primary,
                                isLoading: model.sending == .wake, fullWidth: true
                            ) {
                                model.choose(.wake)
                            }
                            .disabled(sending || !hasMAC)
                            .accessibilityIdentifier("monitor.windows.power.wake")
                            Text(WindowsMessages.wakeHint)
                                .font(Typography.caption)
                                .foregroundStyle(.inkSoft)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(Spacing.lg)
            }
            .background(.canvas)
            .navigationTitle(WindowsMessages.powerTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WindowsMessages.powerCancel) { dismiss() }
                        .disabled(sending)
                }
            }
        }
        .sheetDetents([.medium, .large])
        .onChange(of: model.pending) { _, action in
            if let action { asked = action }
        }
        // 用 alert 而不是 confirmationDialog：破坏性动作在系统确认框里再问一次，与 Linux 电源一致。
        .alert(
            (model.pending ?? asked).map(WindowsPowerPresentation.confirmAlertTitle) ?? "",
            isPresented: Binding(
                get: { model.pending != nil },
                set: { if !$0 { model.cancelPending() } }),
            presenting: model.pending
        ) { action in
            Button(WindowsMessages.powerCancel, role: .cancel) {}
            Button(
                WindowsPowerPresentation.label(action),
                role: action == .wake || action == .sleep ? nil : .destructive
            ) {
                Task {
                    if await model.confirm(action) { dismiss() }
                }
            }
        }
    }
}
