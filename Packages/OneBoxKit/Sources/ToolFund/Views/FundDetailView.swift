import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundDetailView 是一只基金的详情页：顶上是与列表里同一行（没有箭头）、份额与成本、待确认的流水（可撤销），
/// 下面是两组操作：校准持仓、买入·卖出、定投、流水；改名、归档。对应 Web 把卡片点开之后的样子；手机上做成推入的二级页，
/// 六个操作与待确认列表放在卡片里会把整页持仓挤得很长。
/// 页面内容从视图模型里按编号取：写操作之后重读到的新数据直接显示；归档之后这只基金不在持仓里了，页面随之退回。
struct FundDetailView: View {
    let model: FundsViewModel
    let actions: FundActionsModel
    let services: FundServices
    let fundID: Int

    @Environment(\.dismiss) private var dismiss
    @State private var sheet: FundSheet?
    @State private var pendingRevoke: PendingItem?
    @State private var confirmingArchive = false

    private var fund: Fund? { model.fund(id: fundID) }

    var body: some View {
        PageScaffold {
            if let fund {
                GroupedSection {
                    FundCardView(fund: fund, idPrefix: "fund.detail", showsChevron: false)
                }
                holdingsGroup(fund)
                if !fund.pending.isEmpty {
                    pendingGroup(fund)
                }
                actionGroups(fund)
            } else {
                EmptyState(systemImage: "tray", title: FundManageMessages.fundGone)
                    .accessibilityIdentifier("fund.detail.gone")
            }
        }
        .refreshable { await model.refresh() }
        .navigationTitle(fund.map(FundPresentation.displayName) ?? "")
        .toolbarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { FundSheetView(sheet: $0) }
        .alert(
            FundManageMessages.revokeTitle, isPresented: confirmingRevoke, presenting: pendingRevoke
        ) { item in
            Button(FundManageMessages.cancel, role: .cancel) {}
            Button(FundManageMessages.confirmRevoke, role: .destructive) {
                Task { await actions.revoke(item) }
            }
        } message: { item in
            Text(FundManageMessages.revokeMessage(FundManagePresentation.pendingLine(item)))
        }
        .alert(FundManageMessages.archiveTitle, isPresented: $confirmingArchive) {
            Button(FundManageMessages.cancel, role: .cancel) {}
            Button(FundManageMessages.confirmArchive, role: .destructive) { archive() }
        } message: {
            Text(FundManageMessages.archiveDescription + "\n" + FundManageMessages.archiveWarning)
        }
        // 撤销与归档的确认框弹出时给一下警告触觉；取消时不给。
        .haptic(trigger: pendingRevoke?.id) { _, new in new == nil ? nil : .warning }
        .haptic(trigger: confirmingArchive) { _, new in new ? .warning : nil }
    }

    private var confirmingRevoke: Binding<Bool> {
        Binding(get: { pendingRevoke != nil }, set: { if !$0 { pendingRevoke = nil } })
    }

    private func archive() {
        guard let fund else { return }
        Task {
            if await actions.archive(fund) { dismiss() }
        }
    }

    // MARK: 份额与待确认

    private func holdingsGroup(_ fund: Fund) -> some View {
        GroupedSection {
            Text(verbatim: FundManagePresentation.holdingsLine(fund))
                .font(Typography.rowDetail.monospacedDigit())
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                .accessibilityIdentifier("fund.detail.holdings")
        }
    }

    private func pendingGroup(_ fund: Fund) -> some View {
        GroupedSection(FundManageMessages.pendingTitle) {
            ForEach(fund.pending) { item in
                // 放不下就让撤销换到下一行，日期不被拦腰折断。
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: Spacing.sm) {
                        pendingText(item)
                        Spacer(minLength: Spacing.sm)
                        revokeButton(item)
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        pendingText(item)
                        revokeButton(item)
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func pendingText(_ item: PendingItem) -> some View {
        Text(verbatim: FundManagePresentation.pendingLine(item))
            .font(Typography.rowDetail.monospacedDigit())
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("fund.detail.pending.\(item.id)")
    }

    private func revokeButton(_ item: PendingItem) -> some View {
        OneBoxButton(FundManageMessages.revoke, variant: .plain, size: .small) {
            pendingRevoke = item
        }
        .disabled(actions.isBusy)
        .accessibilityIdentifier("fund.detail.revoke.\(item.id)")
    }

    // MARK: 操作

    /// actionGroups 是六个操作，分两组：常用的四个（校准、买入·卖出、定投、流水），然后是改名与归档；每个是整行可点的一行。
    /// 不用 `LazyVGrid`：懒加载的网格只造出屏幕里的格子，屏幕外的按钮在无障碍树里不存在，读屏与界面测试都找不到。
    @ViewBuilder
    private func actionGroups(_ fund: Fund) -> some View {
        GroupedSection {
            ForEach(DetailAction.frequent) { actionRow($0, fund) }
        }
        GroupedSection {
            ForEach(DetailAction.occasional) { actionRow($0, fund) }
        }
    }

    private func actionRow(_ item: DetailAction, _ fund: Fund) -> some View {
        GroupedButtonRow(item.title, systemImage: item.symbol) {
            perform(item, fund)
        }
        .disabled(actions.isBusy)
        .accessibilityIdentifier("fund.detail.action.\(item.id)")
    }

    private func perform(_ item: DetailAction, _ fund: Fund) {
        switch item {
        case .calibrate: sheet = services.makeCalibrate(fund)
        case .trade: sheet = services.makeTrade(fund, today: model.payload?.today ?? "")
        case .dca: sheet = services.makeDca(fund)
        case .transactions: sheet = services.makeTransactions(fund)
        case .rename: sheet = services.makeRename(fund)
        case .archive: confirmingArchive = true
        }
    }
}

/// DetailAction 是详情页的六个操作：`frequent` 是常用的四个，`occasional` 是改名与归档，两组各是一个分组。
private enum DetailAction: String, Identifiable {
    case calibrate, trade, dca, transactions, rename, archive

    var id: String { rawValue }

    static let frequent: [DetailAction] = [.calibrate, .trade, .dca, .transactions]
    static let occasional: [DetailAction] = [.rename, .archive]

    var title: String {
        switch self {
        case .calibrate: FundManageMessages.calibrate
        case .trade: FundManageMessages.trade
        case .dca: FundManageMessages.dca
        case .transactions: FundManageMessages.transactions
        case .rename: FundManageMessages.rename
        case .archive: FundManageMessages.archive
        }
    }

    var symbol: String {
        switch self {
        case .calibrate: "slider.horizontal.3"
        case .trade: "arrow.left.arrow.right"
        case .dca: "calendar.badge.clock"
        case .transactions: "list.bullet.rectangle"
        case .rename: "pencil"
        case .archive: "archivebox"
        }
    }
}
