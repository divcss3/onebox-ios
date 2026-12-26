import OneBoxCore
import OneBoxDesign
import SwiftUI

/// MacosManagerView 是 Windows 主机页顶部的 macOS 虚拟机管理卡片：显示最近一次 SSH 探测结果，
/// 给「启动 macOS」「关机 macOS」两个按钮；点按钮后再经系统确认弹窗确认，成功才提示已发出。
/// 任何一条队列里的待领命令（包括 Windows 电源）都会让两个按钮禁用并显示原因。
struct MacosManagerView: View {
    let status: WindowsStatus?
    @Bindable var model: MacosViewModel
    /// asked 是最近一次问的动作：弹窗收起的那一小段时间里 `model.pending` 已经清掉，标题仍要写着它，免得闪成空白。
    @State private var asked: WindowsMacosAction?

    var body: some View {
        let pending = MacosPresentation.pendingText(status)
        let blocked = !MacosPresentation.canManage(status) || pending != nil || model.sending != nil
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(MacosMessages.title)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                    Spacer(minLength: Spacing.sm)
                    HStack(spacing: Spacing.xs) {
                        Circle()
                            .fill(MacosPresentation.statusTone(status).color)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(MacosPresentation.statusText(status))
                            .font(Typography.note)
                            .foregroundStyle(.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("monitor.macos.status")
                }
                if let pending {
                    Text(pending)
                        .font(Typography.note)
                        .foregroundStyle(.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.sm)
                        .background(Token.shade.opacity(0.05), in: .rect(cornerRadius: Radius.control))
                        .accessibilityIdentifier("monitor.macos.pending")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.sm) {
                        actions(blocked: blocked)
                    }
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        actions(blocked: blocked)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .onChange(of: model.pending) { _, action in
            if let action { asked = action }
        }
        .alert(
            (model.pending ?? asked).map(MacosPresentation.confirmAlertTitle) ?? "",
            isPresented: Binding(
                get: { model.pending != nil },
                set: { if !$0 { model.cancelPending() } }),
            presenting: model.pending
        ) { action in
            Button(MacosMessages.alertCancel, role: .cancel) {}
            Button(MacosPresentation.label(action), role: action == .stop ? .destructive : nil) {
                Task { await model.confirm(action) }
            }
        }
    }

    @ViewBuilder
    private func actions(blocked: Bool) -> some View {
        OneBoxButton(
            MacosMessages.start, variant: .secondary, isLoading: model.sending == .start, fullWidth: true
        ) {
            model.choose(.start)
        }
        .disabled(blocked)
        .accessibilityHint(MacosMessages.startHint)
        .accessibilityIdentifier("monitor.macos.start")
        OneBoxButton(
            MacosMessages.stop, variant: .danger, isLoading: model.sending == .stop, fullWidth: true
        ) {
            model.choose(.stop)
        }
        .disabled(blocked)
        .accessibilityHint(MacosMessages.stopHint)
        .accessibilityIdentifier("monitor.macos.stop")
    }
}
