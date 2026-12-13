import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundRootView 是「基金」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct FundRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                FundPage(context: context)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.fund.root")
    }
}

/// FundPage 是整页：汇总卡，「收益」，展开的「持仓」（点一行推入详情页），以及页面底部折叠的「已归档」。
private struct FundPage: View {
    @State private var session: FundSession
    @State private var sheet: FundSheet?

    init(context: ToolContext) {
        _session = State(initialValue: FundSession(context: context))
    }

    private var model: FundsViewModel { session.model }

    private var showsSort: Bool {
        model.holdingsOpen && !(model.payload?.funds.isEmpty ?? true)
    }

    var body: some View {
        PageScaffold {
            SummaryCardView(model: model) { openAdd() }
            if let history = model.history {
                ReturnSectionView(funds: model, history: history)
            }
            if let payload = model.payload {
                HoldingsSectionView(model: model, payload: payload)
            } else if model.state.isLoading {
                HoldingsPlaceholder()
            }
            if let payload = model.payload, !payload.archived.isEmpty {
                ArchivedSectionView(items: payload.archived, actions: session.actions)
            }
        }
        .refreshable { await model.refresh() }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if showsSort {
                    FundSortMenu(model: model)
                }
                PageAction(FundManageMessages.addFund, systemImage: "plus") { openAdd() }
                    .accessibilityIdentifier("fund.add.open")
            }
        }
        .haptic(.selection, trigger: model.sort)
        .onToolRunning(
            start: { model.start() },
            pause: { model.pause() },
            resume: { model.resume() }
        )
        .navigationDestination(for: FundRoute.self) { route in
            FundDetailView(model: model, actions: session.actions, services: session.services, fundID: route.id)
        }
        .sheet(item: $sheet) { FundSheetView(sheet: $0) }
    }

    private func openAdd() {
        sheet = session.services.makeAdd()
    }
}
