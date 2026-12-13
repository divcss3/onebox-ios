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
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.fund.root")
    }
}

/// FundPage 是整页：汇总卡，「收益」，「持仓」（默认展开，点一行推入详情页），以及页面底部折叠的「已归档」。
/// 导航栏右侧是页面级操作：「添加基金」与持仓的排序菜单（持仓展开且有基金时才有，收起后没有东西可排）。
/// 汇总与「收益」自己带着加载中、失败与空状态（与 Web 一致）；持仓在读到之前是一个骨架，读失败就不摆，已归档要等读到数据之后才出现。
private struct FundPage: View {
    @State private var session: FundSession
    @State private var sheet: FundSheet?

    init(context: ToolContext) {
        _session = State(initialValue: FundSession(context: context))
    }

    private var model: FundsViewModel { session.model }

    /// showsSort 为真时导航栏里有排序菜单：只有持仓摆在页面上（展开、且至少一只）才有东西可排。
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
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；推入详情页时本页并不「消失」，读数照常刷新。
        // 整个页面被换掉时视图模型随之释放，轮询跟着停。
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
