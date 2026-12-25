import OneBoxCore
import OneBoxDesign
import SwiftUI

/// TransactionsSheet 是「流水」弹层：这只基金的全部流水，新的在上；左划一笔出现「撤销」，点了先问一句再撤。
/// 确认框挂在弹层上而不是行上：滑动操作收起时行会重建，挂在行上的确认框会被一起打断。
/// 失败都写在弹层里（读不到时带「重试」，撤销不成时在列表上方），就近看到。
struct TransactionsSheet: View {
    let model: TransactionsModel

    @Environment(\.dismiss) private var dismiss
    @State private var pendingRevoke: FundTransaction?

    var body: some View {
        NavigationStack {
            content
                .background(Token.canvas)
                .navigationTitle(FundManageMessages.transactions)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(FundManageMessages.close) { dismiss() }
                            .accessibilityIdentifier("fund.transactions.close")
                    }
                }
        }
        .task { await model.load() }
        .alert(
            FundManageMessages.revokeTitle, isPresented: isConfirming, presenting: pendingRevoke
        ) { transaction in
            Button(FundManageMessages.cancel, role: .cancel) {}
            Button(FundManageMessages.confirmRevoke, role: .destructive) {
                Task { await model.revoke(transaction) }
            }
        } message: { transaction in
            Text(FundManageMessages.revokeMessage(FundManagePresentation.transactionTitle(transaction)))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.transactions")
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { pendingRevoke != nil }, set: { if !$0 { pendingRevoke = nil } })
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            LoadingPlaceholder(rows: 5)
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .failed(let message):
            InlineAlert(message: message) { Task { await model.load() } }
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .loaded(let items):
            list(items)
        }
    }

    @ViewBuilder
    private func list(_ items: [FundTransaction]) -> some View {
        if items.isEmpty {
            EmptyState(systemImage: "list.bullet.rectangle", title: FundManageMessages.noTransactions)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            List {
                if let failure = model.failure {
                    InlineAlert(message: failure)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("fund.transactions.failure")
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                ForEach(items) { transaction in
                    row(transaction)
                        .listRowBackground(Color.surface)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    private func row(_ transaction: FundTransaction) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: FundManagePresentation.transactionTitle(transaction))
                .font(Typography.rowTitle.monospacedDigit())
                .foregroundStyle(.ink)
            if let detail = FundManagePresentation.transactionDetail(transaction) {
                Text(verbatim: detail)
                    .font(Typography.rowTitle.monospacedDigit())
                    .foregroundStyle(.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: Metrics.minTapTarget)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fund.tx.\(transaction.id)")
        // 滑动里的撤销不用 `.destructive` 角色：那个角色会让系统当场播放「行被删掉」的动画，
        // 还没确认就把行收走。红色靠 `tint`。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                pendingRevoke = transaction
            } label: {
                Text(FundManageMessages.revoke)
            }
            .tint(Color.danger)
            .accessibilityIdentifier("fund.tx.revoke.\(transaction.id)")
        }
        .disabled(model.revokingID == transaction.id)
    }
}
