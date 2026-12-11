import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BackupRootView 是「异地备份」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct BackupRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                BackupPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.backup.root")
    }
}

/// BackupPage 是整页：提醒、状态与操作、没配齐时的步骤清单、备份记录与「备份了什么」，每块是一个分组。
private struct BackupPage: View {
    @State private var model: BackupViewModel
    /// confirmsDisconnect 为真时弹出断开确认；确认框挂在页面上，不挂在按钮上。
    @State private var confirmsDisconnect = false

    init(context: ToolContext) {
        _model = State(initialValue: BackupViewModel(context: context))
    }

    var body: some View {
        PageScaffold {
            content
        }
        .refreshable { await model.refresh() }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；整个页面被换掉时视图模型随之释放，轮询跟着停。
        // 不能在 `onDisappear` 里 `stop()`：标签切走也会走到那里，而 `stop()` 之后轮询再也开不起来。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
        // 用 alert 而不是 confirmationDialog：后者在新系统上是个指向别处的气泡，还会省掉「取消」按钮。
        .alert(BackupMessages.disconnectTitle, isPresented: $confirmsDisconnect) {
            Button("取消", role: .cancel) {}
            Button(BackupMessages.disconnect, role: .destructive) {
                Task { await model.disconnect() }
            }
        } message: {
            Text(BackupMessages.disconnectMessage)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.listState {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 4) }
        case .failed(let message):
            InlineAlert(title: BackupMessages.loadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let status):
            loaded(status)
        }
    }

    @ViewBuilder
    private func loaded(_ status: BackupStatus) -> some View {
        if model.refreshFailed || !status.warnings.isEmpty {
            VStack(spacing: Spacing.sm) {
                if model.refreshFailed {
                    StaleNote()
                }
                ForEach(status.warnings, id: \.self) { warning in
                    StaleNote(warning, systemImage: "exclamationmark.triangle", identifier: "backup.warning")
                }
            }
        }
        StatusCardView(
            status: status, busy: model.busy, canRun: model.canRun,
            onRun: { Task { await model.run() } },
            onAskDisconnect: { confirmsDisconnect = true })
        if !status.ready {
            SetupCardView(
                setup: status.setup, authorization: status.authorization, busy: model.busy,
                onConnect: { Task { await model.connect() } },
                onCopyCode: { model.copyCode($0) })
        }
        historySection(status)
        aboutSection
    }

    private func historySection(_ status: BackupStatus) -> some View {
        GroupedSection(BackupMessages.historyTitle) {
            if status.history.isEmpty {
                EmptyHint(BackupMessages.historyEmpty)
                    .padding(Spacing.lg)
                    .accessibilityIdentifier("backup.historyEmpty")
            } else {
                ForEach(status.history) { RunRowView(run: $0) }
            }
        }
    }

    private var aboutSection: some View {
        GroupedSection(BackupMessages.aboutTitle) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(BackupMessages.aboutLines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text("•").accessibilityHidden(true)
                        Text(line)
                    }
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.about")
    }
}
