import OneBoxDesign
import SwiftUI

/// PowerToolbarView 是导航栏右侧的电源入口：菜单选动作，系统弹窗确认后才发请求。
/// 不依赖页面上任何一块读数：读不到指标时也要能重启。
struct PowerToolbarView: View {
    @Bindable var model: PowerViewModel
    /// asked 是最近一次问的动作：弹窗收起的那一小段时间里 `model.pending` 已经清掉，标题仍要写着它，免得闪成空白。
    @State private var asked: PowerAction?

    var body: some View {
        Group {
            if model.sending != nil {
                ProgressView()
            } else {
                PageMenu("电源", systemImage: "power") {
                    Button(role: .destructive) {
                        model.choose(.reboot)
                    } label: {
                        Text(PowerMessages.rebootLabel)
                    }
                    .accessibilityIdentifier("monitor.power.menu.reboot")
                    Button(role: .destructive) {
                        model.choose(.poweroff)
                    } label: {
                        Text(PowerMessages.poweroffLabel)
                    }
                    .accessibilityIdentifier("monitor.power.menu.poweroff")
                }
            }
        }
        .accessibilityLabel("电源")
        .accessibilityIdentifier("monitor.power")
        .disabled(model.sending != nil)
        .onChange(of: model.pending) { _, action in
            if let action { asked = action }
        }
        // 用 alert 而不是 confirmationDialog：后者在新系统上是个指向别处的气泡，还会省掉「取消」按钮。
        .alert(
            (model.pending ?? asked).map(PowerPresentation.confirmAlertTitle) ?? "",
            isPresented: Binding(get: { model.pending != nil }, set: { if !$0 { model.cancelPending() } }),
            presenting: model.pending
        ) { action in
            Button(PowerMessages.alertCancel, role: .cancel) {}
            Button(PowerPresentation.label(action), role: .destructive) {
                // 点按钮时 SwiftUI 会先把 `pending` 清掉，所以动作取弹窗带来的这一份。
                Task { await model.confirm(action) }
            }
        }
    }
}
