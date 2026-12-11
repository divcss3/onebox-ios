import OneBoxCore
import OneBoxDesign
import SwiftUI

/// RewardsRootView 是「微软积分」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct RewardsRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                RewardsPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.rewards.root")
    }
}

/// RewardsRoute 是从根页推入的二级页：目前只有日志。
private enum RewardsRoute: Hashable {
    case logs
}

/// RewardsPage 是整页：服务、定时运行、账号、运行记录与最近的错误，以及日志的入口；服务没装时只有一块说明。
/// 添加账号是导航栏右侧的操作；账号表单、定时表单与删除确认都从这里呈现，日志推入二级页。
private struct RewardsPage: View {
    @State private var model: RewardsViewModel
    @State private var accountForm: AccountFormModel?
    @State private var scheduleEditor: ScheduleEditorModel?
    /// pendingRemoval 是点了「删除」、正在等确认的账号。
    @State private var pendingRemoval: Account?

    init(context: ToolContext) {
        _model = State(initialValue: RewardsViewModel(context: context))
    }

    var body: some View {
        PageScaffold {
            content
        }
        .refreshable { await model.refresh() }
        // 没装服务时没有账号可加；还没读到总览时也还不知道装没装。
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if model.load.value?.installed == true {
                    PageAction(RewardsMessages.addAccount, systemImage: "plus") { openAddAccount() }
                        .accessibilityIdentifier("rewards.addAccount")
                }
            }
        }
        // 日志页只拿接口：它自己的读取与状态都在它自己的模型里，根页的轮询照常继续（推入时根页并不「消失」）。
        .navigationDestination(for: RewardsRoute.self) { _ in
            LogsPageView(api: model.api)
        }
        .sheet(item: $accountForm) { AccountFormView(model: $0).sheetDetents() }
        .sheet(item: $scheduleEditor) { ScheduleEditorView(model: $0).sheetDetents([.medium, .large]) }
        .alert(
            RewardsMessages.deleteTitle,
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { account in
            Button(RewardsMessages.confirmDelete, role: .destructive) {
                Task { await model.remove(account) }
            }
            Button(RewardsMessages.cancel, role: .cancel) {}
        } message: { account in
            Text(RewardsMessages.deleteMessage(account.email))
        }
        // 弹出的是「这一步不能反悔」的确认，给一下警告触觉；取消时不给。
        .haptic(trigger: pendingRemoval?.index) { _, new in new == nil ? nil : .warning }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；推入日志页时本页并不「消失」，状态照常刷新。
        // 整个页面被换掉时视图模型随之释放，轮询跟着停。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }

    private func openAddAccount() {
        accountForm = model.makeAccountForm(for: nil)
    }

    @ViewBuilder
    private var content: some View {
        switch model.load {
        case .loading:
            RewardsPlaceholder()
        case .failed(let message):
            InlineAlert(title: RewardsMessages.loadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let overview):
            if overview.installed {
                loaded(overview)
            } else {
                notInstalled
            }
        }
    }

    private var notInstalled: some View {
        EmptyState(
            systemImage: "shippingbox", title: RewardsMessages.notInstalledTitle,
            message: RewardsMessages.notInstalledNote
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.notInstalled")
    }

    private func loaded(_ overview: Overview) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if model.refreshFailed || !overview.degraded.isEmpty {
                notices(overview)
            }
            ServiceCardView(model: model, overview: overview)
            if let schedule = overview.schedule {
                ScheduleSectionView(schedule: schedule) { scheduleEditor = model.makeScheduleEditor() }
            }
            accountsSection(overview)
            // 记录和错误都是脚本的流水，平时不需要看：默认收起，账号一组里已经写明了每个账号的结果。
            historySection(overview)
            if !overview.errors.isEmpty {
                errorsSection(overview)
            }
            logsSection
        }
    }

    /// notices 是顶上的两句提醒：刷新失败（下面是上一次的内容），或总览里有几块数据没读到。
    private func notices(_ overview: Overview) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if model.refreshFailed {
                StaleNote()
            }
            if !overview.degraded.isEmpty {
                StaleNote(
                    RewardsMessages.degradedNote, systemImage: "exclamationmark.triangle",
                    identifier: "rewards.degraded")
            }
        }
    }

    // MARK: 账号

    private func accountsSection(_ overview: Overview) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            GroupedHeader(RewardsMessages.accountsTitle)
                .padding(.horizontal, Spacing.lg)
            if overview.accounts.isEmpty {
                noAccounts
            } else {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(overview.accounts) { account in
                        AccountCardView(
                            account: account, presentation: AccountPresentation(account), canRun: model.canRunOne,
                            isRemoving: model.removing == account.index,
                            onRun: { Task { await model.run(account: account) } },
                            onEdit: { accountForm = model.makeAccountForm(for: account) },
                            onDelete: { pendingRemoval = account })
                    }
                }
            }
        }
    }

    /// noAccounts 是还没有账号时的一组：一句邀请，下面直接放一行「添加账号」，话里说的「点添加账号」找得到。
    private var noAccounts: some View {
        GroupedSection {
            EmptyHint(RewardsMessages.noAccounts)
                .padding(Spacing.lg)
                .accessibilityIdentifier("rewards.noAccounts")
            GroupedButtonRow(RewardsMessages.addAccount, systemImage: "plus") { openAddAccount() }
                .accessibilityIdentifier("rewards.noAccounts.add")
        }
    }

    // MARK: 运行记录、最近的错误与日志

    /// historySection 与 errorsSection 的标题是分组外的一行小字加箭头，点开是一个分组，一轮或一条一行。
    private func historySection(_ overview: Overview) -> some View {
        DisclosureSection(identifier: "rewards.history", headerInset: Spacing.lg) { _ in
            GroupedHeader(RewardsMessages.historyTitle)
        } content: {
            if overview.history.isEmpty {
                GroupedSection {
                    EmptyHint(RewardsMessages.noHistory)
                        .padding(Spacing.lg)
                        .accessibilityIdentifier("rewards.history.empty")
                }
            } else {
                HistoryListView(runs: RewardsHistory.rows(overview.history))
            }
        }
    }

    private func errorsSection(_ overview: Overview) -> some View {
        DisclosureSection(identifier: "rewards.errors", headerInset: Spacing.lg) { _ in
            GroupedHeader(RewardsMessages.errorsTitle(overview.errors.count))
        } content: {
            ErrorLinesView(entries: overview.errors)
        }
    }

    /// logsSection 只是一个入口：点了才推入日志页去读，平时不给 Rewards 服务添负担。
    private var logsSection: some View {
        GroupedSection(RewardsMessages.logsTitle) {
            NavigationLink(value: RewardsRoute.logs) {
                GroupedRow(
                    RewardsMessages.openLogs, subtitle: RewardsMessages.logsIntro, systemImage: "doc.text",
                    showsChevron: true)
            }
            .buttonStyle(.groupedRow)
            .accessibilityIdentifier("rewards.logs.open")
        }
    }
}
