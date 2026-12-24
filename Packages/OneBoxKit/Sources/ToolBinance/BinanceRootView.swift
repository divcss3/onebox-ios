import Foundation
import OneBoxCore
import OneBoxDesign
import SwiftUI

public struct BinanceRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                BinancePage(context: context)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.binance.root")
    }
}

/// BinanceSheet 是页面上能弹出的几种弹层。编辑与添加交易对的草稿跟着弹层一起走：
/// 弹层里放的永远是点按那一刻建好的草稿，不会和页面上另存的一份对不上。
private enum BinanceSheet: Identifiable {
    case pair(PairEditorDraft)
    case sort
    case order(OrderDraft)
    case modify(ModifyOrderDraft)

    var id: String {
        switch self {
        case .pair(let draft): "pair-\(draft.id)"
        case .sort: "sort"
        case .order(let draft): "order-\(draft.id.uuidString)"
        case .modify(let draft): "modify-\(draft.id)"
        }
    }
}

private struct BinancePage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model: BinanceViewModel
    @State private var chart: BinanceChartModel
    @State private var cross: BinanceCrossModel
    @State private var balance: BinanceBalanceModel
    @State private var spark: BinanceSparkModel
    @State private var sheet: BinanceSheet?
    @State private var expandedPositions: Set<String> = []
    @State private var expandedOrders: Set<String> = []
    @State private var activeForms: [String: BinancePositionForm] = [:]
    @State private var manualCloseDrafts: [String: ManualCloseDraft] = [:]
    @State private var stopLossDrafts: [String: StopLossDraft] = [:]
    @State private var closeStep = TwoStepController()
    @State private var closePositionID: String?

    init(context: ToolContext) {
        let api = LiveBinanceAPI(client: context.api)
        _model = State(initialValue: BinanceViewModel(api: api, toasts: context.toasts))
        _chart = State(initialValue: BinanceChartModel(api: api))
        _cross = State(initialValue: BinanceCrossModel(api: api))
        _balance = State(initialValue: BinanceBalanceModel(api: api))
        _spark = State(initialValue: BinanceSparkModel(api: api))
    }

    var body: some View {
        ScrollViewReader { proxy in
            page(proxy: proxy)
        }
    }

    private func page(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                banners
                BalanceCardView(
                    balance: balance.balance, error: balance.error, stats: model.stats,
                    showsStats: model.state != nil || model.stats != nil)
                if model.isLoading { BinancePlaceholder() }
                if !model.pairs.isEmpty {
                    pairRow
                }
                if model.state != nil || !model.pairs.isEmpty {
                    tabBarRow
                    tabContent(proxy: proxy)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.canvas)
        .refreshable { await refreshAll() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PageAction(BinanceMessages.addPair, systemImage: "plus") { openAddPair() }
                    .accessibilityIdentifier("binance.add.pair")
            }
        }
        .onToolRunning(
            start: {
                model.start()
                balance.start()
                spark.setPairs(model.pairs)
                spark.start()
            },
            pause: {
                model.pause()
                balance.pause()
                chart.pause()
                spark.pause()
            },
            resume: {
                model.resume()
                balance.resume()
                chart.resume()
                spark.resume()
            }
        )
        .onChange(of: model.pairs.map { "\($0.symbol):\(BinanceSpark.sessionKey($0.session))" }) { _, _ in
            spark.setPairs(model.pairs)
        }
        .onChange(of: model.writesBlocked) { _, blocked in
            if blocked { cancelCloseArm() }
        }
        .onChange(of: model.selectedTab) { _, _ in clearPositionForms() }
        .onChange(of: model.positions) { _, positions in syncPositionDrafts(positions) }
        .onChange(of: model.orders) { _, orders in
            syncModifyDraft(orders)
            syncExpandedOrders(orders)
        }
        .sheet(item: $sheet) { present in
            switch present {
            case .pair(let draft):
                PairEditorSheet(
                    draft: draft, busy: model.busy == .pair,
                    onCancel: { sheet = nil },
                    onSave: { Task { await savePair(draft) } },
                    onDelete: { Task { await deletePair(draft) } })
            case .sort:
                PairSortSheet(model: model, onDone: { sheet = nil })
            case .order(let draft):
                OrderSheetView(
                    draft: draft, model: model, writesBlocked: model.writesBlocked, blockReason: model.blockReason,
                    busy: model.busy, chart: chart, cross: cross, onDismiss: { sheet = nil },
                    onBuy: { Task { await order(draft, side: .long) } },
                    onSell: { Task { await order(draft, side: .short) } })
            case .modify(let draft):
                ModifyOrderSheet(
                    draft: draft, busy: model.busy == .modify,
                    onCancel: { sheet = nil },
                    onSubmit: { Task { await submitModify(draft) } })
            }
        }
    }

    private var pairPages: [[BinancePair]] {
        stride(from: 0, to: model.pairs.count, by: 4).map {
            Array(model.pairs[$0..<min($0 + 4, model.pairs.count)])
        }
    }

    private var pairRow: some View {
        // 一页四张卡片按田字格排两列两行，横向滑动翻到下一页；不显示滚动条。
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) {
                ForEach(Array(pairPages.enumerated()), id: \.offset) { _, page in
                    pairPage(page)
                        .containerRelativeFrame(.horizontal) { width, _ in width }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func pairPage(_ page: [BinancePair]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(Array(stride(from: 0, to: page.count, by: 2)), id: \.self) { start in
                HStack(alignment: .top, spacing: Spacing.md) {
                    ForEach(page[start..<min(start + 2, page.count)]) { pair in
                        pairCard(pair)
                    }
                    if start + 1 >= page.count {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func pairCard(_ pair: BinancePair) -> some View {
        PairCardView(
            pair: pair,
            sparkCloses: spark.closes[pair.symbol] ?? [],
            sparkSession: spark.sessionSeries[pair.symbol],
            serverTime: model.state?.serverTime ?? Int64(Date().timeIntervalSince1970 * 1000),
            onEdit: { sheet = .pair(PairEditorDraft(pair: pair)) },
            onOrder: {
                sheet = .order(OrderDraft(pair: pair))
            },
            onSort: openPairSort
        )
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var showTotalPnl: Bool {
        model.selectedTab == .positions && Set(model.positions.map(\.symbol)).count > 1
    }

    private var totalUnrealized: Double {
        model.positions.reduce(0) { $0 + $1.unrealized }
    }

    @ViewBuilder private var tabBarRow: some View {
        if showTotalPnl {
            HStack(alignment: .center, spacing: Spacing.md) {
                BinanceTabBar(
                    tab: $model.selectedTab, positionCount: model.positions.count,
                    orderCount: model.orders.count)
                Spacer(minLength: Spacing.sm)
                Text(
                    verbatim:
                        "\(totalUnrealized < 0 ? BinanceMessages.floatingLoss : BinanceMessages.floatingProfit) "
                        + BinanceFormat.dollar(totalUnrealized)
                )
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(BinanceFormat.tone(totalUnrealized).color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("binance.positions.totalPnl")
            }
        } else {
            BinanceTabBar(
                tab: $model.selectedTab, positionCount: model.positions.count,
                orderCount: model.orders.count)
        }
    }

    @ViewBuilder private func tabContent(proxy: ScrollViewProxy) -> some View {
        switch model.selectedTab {
        case .positions:
            if model.positions.isEmpty {
                EmptyState(systemImage: "tray", title: BinanceMessages.noPositions)
                    .accessibilityIdentifier("binance.empty.positions")
            } else {
                VStack(spacing: Spacing.lg) {
                    ForEach(model.positions) { position in
                        positionCard(position, proxy: proxy)
                    }
                }
            }
        case .orders:
            if model.orders.isEmpty {
                EmptyState(systemImage: "tray", title: BinanceMessages.noOrders)
                    .accessibilityIdentifier("binance.empty.orders")
            } else {
                VStack(spacing: Spacing.lg) {
                    ForEach(model.orders) { order in
                        OrderCardView(
                            order: order, writesBlocked: model.writesBlocked, busy: model.busy,
                            detailsOpen: expandedOrders.contains(order.id),
                            onToggleDetails: { toggleOrderDetails(order.id) },
                            onCancel: {
                                Task {
                                    await model.cancel(
                                        BinanceCancelRequest(symbol: order.symbol, id: order.id))
                                }
                            },
                            onEdit: { field in openModify(order, field: field) })
                    }
                }
            }
        }
    }

    private func positionCard(_ position: BinancePosition, proxy: ScrollViewProxy) -> some View {
        PositionCardView(
            position: position,
            closeOrder: BinanceOrderEdit.closeOrder(for: position, orders: model.orders),
            writesBlocked: model.writesBlocked,
            blockReason: model.blockReason,
            busy: model.busy,
            closeArmed: closePositionID == position.id && closeStep.isArmed,
            activeForm: activeForms[position.id],
            manualDraft: manualCloseDrafts[position.id],
            stopLossDraft: stopLossDrafts[position.id],
            onToggleDetails: { toggleDetails(position.id) },
            detailsOpen: expandedPositions.contains(position.id),
            onCloseTap: { handleCloseTap(position) },
            onCloseConfirm: { confirmClose(position) },
            onToggleForm: { toggleForm(position, form: $0, proxy: proxy) },
            onSubmitManualClose: { Task { await submitManualClose(position.id) } },
            onSubmitStopLoss: { Task { await submitStopLoss(position.id) } }
        )
    }

    @ViewBuilder private var banners: some View {
        if !model.uncertain.isEmpty {
            BinanceBannerView(
                identifier: "binance.uncertain", title: BinanceMessages.uncertainTitle, message: model.uncertain,
                action: BinanceBannerView.Action(
                    title: BinanceMessages.acknowledge, identifier: "binance.uncertain.dismiss"
                ) { model.dismissUncertainty() })
        }
        if let problem = model.state?.problem {
            BinanceBannerView(
                identifier: "binance.problem", title: BinanceMessages.problemTitle, message: problem.message)
        }
        if let link = model.link, link.status != BinanceLink.ok {
            BinanceBannerView(
                identifier: "binance.link", title: BinanceMessages.linkTitle, message: link.message,
                note: model.state == nil ? nil : BinanceMessages.linkStale,
                action: BinanceBannerView.Action(
                    title: BinanceMessages.retry, identifier: "binance.retry"
                ) { Task { await refreshAll() } })
        }
        if !model.failure.isEmpty {
            BinanceBannerView(
                identifier: "binance.failure",
                title: model.state == nil ? BinanceMessages.failureTitleEmpty : BinanceMessages.failureTitleStale,
                message: BinanceMessages.failure(model.failure, hasData: model.state != nil),
                action: BinanceBannerView.Action(
                    title: BinanceMessages.retry, identifier: "binance.retry"
                ) { Task { await refreshAll() } })
        }
        if model.state?.stale == true, model.link?.status == BinanceLink.ok {
            BinanceBannerView(
                identifier: "binance.stale", title: BinanceMessages.problemTitle,
                message: BinanceMessages.staleQuote)
        }
    }

    private func refreshAll() async {
        async let s: Void = model.refresh()
        async let b: Void = balance.refresh()
        async let p: Void = spark.refresh()
        _ = await (s, b, p)
    }

    private func openAddPair() {
        sheet = .pair(PairEditorDraft(pair: nil))
    }

    private func openPairSort() {
        guard model.pairs.count > 1 else { return }
        model.clearPairOrderError()
        sheet = .sort
    }

    private func savePair(_ draft: PairEditorDraft) async {
        if draft.editing {
            guard let body = draft.patchBody() else { return }
            if let err = await model.updatePair(symbol: draft.fullSymbol, body: body) {
                draft.failure = err
                return
            }
        } else {
            guard let body = draft.writeBody() else { return }
            if let err = await model.addPair(body) {
                draft.failure = err
                return
            }
        }
        sheet = nil
    }

    private func deletePair(_ draft: PairEditorDraft) async {
        if let err = await model.deletePair(symbol: draft.fullSymbol) {
            draft.failure = err
            return
        }
        sheet = nil
    }

    private func order(_ draft: OrderDraft, side: BinanceSide) async {
        guard let request = draft.request(side: side) else { return }
        let done = side == .long ? BinanceMessages.orderedLong : BinanceMessages.orderedShort
        if await model.order(request, done: done) == nil {
            sheet = nil
        }
    }

    private func toggleForm(_ position: BinancePosition, form: BinancePositionForm, proxy: ScrollViewProxy) {
        let id = position.id
        if activeForms[id] == form {
            closePositionForm(id)
            return
        }
        activeForms[id] = form
        switch form {
        case .manualClose:
            manualCloseDrafts[id] = ManualCloseDraft(position: position)
            stopLossDrafts[id] = nil
        case .stopLoss:
            stopLossDrafts[id] = StopLossDraft(position: position)
            manualCloseDrafts[id] = nil
        }
        let anchor = BinancePositionForm.scrollID(id)
        // 等展开后的表单完成布局再滚到中间，让整张卡与表单都留在标签栏上方。
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(reduceMotion ? nil : Motion.snappy) {
                proxy.scrollTo(anchor, anchor: .center)
            }
        }
    }

    private func closePositionForm(_ id: String) {
        activeForms[id] = nil
        manualCloseDrafts[id] = nil
        stopLossDrafts[id] = nil
    }

    private func clearPositionForms() {
        activeForms = [:]
        manualCloseDrafts = [:]
        stopLossDrafts = [:]
    }

    private func syncPositionDrafts(_ positions: [BinancePosition]) {
        let ids = Set(positions.map(\.id))
        let stale = activeForms.keys.filter { !ids.contains($0) }
        for id in stale {
            closePositionForm(id)
        }
        for position in positions {
            manualCloseDrafts[position.id]?.update(last: position.last, maxQty: position.qty)
            stopLossDrafts[position.id]?.update(entry: position.entry, qty: position.qty)
        }
    }

    private func syncExpandedOrders(_ orders: [BinanceOrder]) {
        let ids = Set(orders.map(\.id))
        let kept = Set(expandedOrders.filter { ids.contains($0) })
        if kept != expandedOrders {
            expandedOrders = kept
        }
    }

    private func toggleOrderDetails(_ id: String) {
        if expandedOrders.contains(id) {
            expandedOrders.remove(id)
        } else {
            expandedOrders.insert(id)
        }
    }

    private func syncModifyDraft(_ orders: [BinanceOrder]) {
        guard let current = sheet, case .modify(let draft) = current else { return }
        guard let order = orders.first(where: { $0.id == draft.order.id }) else { return }
        draft.update(last: order.last)
    }

    private func openModify(_ order: BinanceOrder, field: BinanceOrderEditField) {
        let maxQty: Double? =
            BinanceOrderEdit.closes(order)
            ? (model.positions.first { $0.symbol == order.symbol && $0.side == order.positionSide }?.qty ?? 0)
            : nil
        sheet = .modify(ModifyOrderDraft(order: order, field: field, maxQty: maxQty))
    }

    private func submitManualClose(_ id: String) async {
        guard let draft = manualCloseDrafts[id], let body = draft.body() else { return }
        if let err = await model.closeLimit(body) {
            draft.failure = err
            return
        }
        closePositionForm(id)
    }

    private func submitStopLoss(_ id: String) async {
        guard let draft = stopLossDrafts[id], let body = draft.body() else { return }
        if let err = await model.setStopLoss(body) {
            draft.failure = err
            return
        }
        closePositionForm(id)
    }

    private func submitModify(_ draft: ModifyOrderDraft) async {
        guard let body = draft.body() else { return }
        if let err = await model.modify(body) {
            draft.failure = err
            return
        }
        sheet = nil
    }

    private func toggleDetails(_ id: String) {
        if expandedPositions.contains(id) {
            expandedPositions.remove(id)
            closePositionForm(id)
        } else {
            expandedPositions.insert(id)
        }
    }

    private func handleCloseTap(_ position: BinancePosition) {
        if closePositionID != position.id {
            closeStep.cancel()
            closePositionID = position.id
        }
        _ = closeStep.tap()
    }

    private func confirmClose(_ position: BinancePosition) {
        guard closeStep.isArmed else { return }
        Task {
            await model.close(BinanceCloseRequest(symbol: position.symbol, side: position.side))
            cancelCloseArm()
        }
    }

    private func cancelCloseArm() {
        closeStep.cancel()
        closePositionID = nil
    }
}
