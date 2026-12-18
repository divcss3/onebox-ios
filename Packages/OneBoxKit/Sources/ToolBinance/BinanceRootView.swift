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

private enum BinanceSheet: Identifiable {
    case addPair
    case edit(BinancePair)
    case order(BinancePair)

    var id: String {
        switch self {
        case .addPair: "add"
        case .edit(let p): "edit-\(p.symbol)"
        case .order(let p): "order-\(p.symbol)"
        }
    }
}

private struct BinancePage: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: BinanceViewModel
    @State private var chart: BinanceChartModel
    @State private var cross: BinanceCrossModel
    @State private var history: BinanceHistoryModel
    @State private var sheet: BinanceSheet?
    @State private var editor = PairEditorDraft(pair: nil)
    @State private var expandedPositions: Set<String> = []
    @State private var closeStep = TwoStepController()
    @State private var closePositionID: String?

    init(context: ToolContext) {
        let api = LiveBinanceAPI(client: context.api)
        _model = State(initialValue: BinanceViewModel(api: api, toasts: context.toasts))
        _chart = State(initialValue: BinanceChartModel(api: api))
        _cross = State(initialValue: BinanceCrossModel(api: api))
        _history = State(initialValue: BinanceHistoryModel(api: api))
    }

    var body: some View {
        PageScaffold {
            banners
            if model.isLoading { BinancePlaceholder() }
            if !model.pairs.isEmpty {
                pairGrid
            }
            if model.state != nil || !model.pairs.isEmpty {
                BinanceTabBar(
                    tab: $model.selectedTab, positionCount: model.positions.count,
                    orderCount: model.orders.count)
                tabContent
            }
            if model.state != nil || model.stats != nil || history.history != nil {
                StatsCardView(stats: model.stats, history: history.history)
            }
        }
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
                history.start()
            },
            pause: {
                model.pause()
                history.pause()
                chart.pause()
            },
            resume: {
                model.resume()
                history.resume()
                chart.resume()
            }
        )
        .onChange(of: model.stats?.total.pnl) { _, total in
            if let total { history.noteTotal(total) }
        }
        .onChange(of: model.writesBlocked) { _, blocked in
            if blocked { cancelCloseArm() }
        }
        .onChange(of: model.state?.observedAt) { _, _ in cancelCloseArm() }
        .sheet(item: $sheet) { present in
            switch present {
            case .addPair, .edit:
                PairEditorSheet(
                    draft: editor, busy: model.busy == .pair,
                    onCancel: { sheet = nil },
                    onSave: { Task { await savePair() } },
                    onDelete: { Task { await deletePair() } })
            case .order(let pair):
                OrderSheetView(
                    pair: pair, writesBlocked: model.writesBlocked, blockReason: model.blockReason,
                    busy: model.busy, resetKey: orderResetKey(pair),
                    chart: chart, cross: cross, onDismiss: { sheet = nil },
                    observedAt: model.state?.observedAt,
                    onBuy: { Task { await order(pair, side: .long) } },
                    onSell: { Task { await order(pair, side: .short) } })
            }
        }
    }

    private var pairGrid: some View {
        let columns =
            dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible(), spacing: Spacing.md, alignment: .top)]
            : [
                GridItem(.flexible(), spacing: Spacing.md, alignment: .top),
                GridItem(.flexible(), spacing: Spacing.md, alignment: .top),
            ]
        return LazyVGrid(columns: columns, spacing: Spacing.md) {
            ForEach(model.pairs) { pair in
                PairCardView(
                    pair: pair,
                    onEdit: {
                        editor = PairEditorDraft(pair: pair)
                        sheet = .edit(pair)
                    },
                    onOrder: {
                        sheet = .order(pair)
                    })
            }
        }
    }

    @ViewBuilder private var tabContent: some View {
        switch model.selectedTab {
        case .positions:
            if model.positions.isEmpty {
                EmptyState(systemImage: "tray", title: BinanceMessages.noPositions)
                    .accessibilityIdentifier("binance.empty.positions")
            } else {
                VStack(spacing: Spacing.lg) {
                    ForEach(model.positions) { position in
                        PositionCardView(
                            position: position,
                            writesBlocked: model.writesBlocked,
                            blockReason: model.blockReason,
                            busy: model.busy,
                            closeArmed: closePositionID == position.id && closeStep.isArmed,
                            onToggleDetails: { toggleDetails(position.id) },
                            detailsOpen: expandedPositions.contains(position.id),
                            onCloseTap: { handleCloseTap(position) },
                            onCloseConfirm: { confirmClose(position) })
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
                            onCancel: {
                                Task {
                                    await model.cancel(
                                        BinanceCancelRequest(symbol: order.symbol, id: order.id))
                                }
                            })
                    }
                }
            }
        }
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
        async let h: Void = history.refresh()
        _ = await (s, h)
    }

    private func openAddPair() {
        editor = PairEditorDraft(pair: nil)
        sheet = .addPair
    }

    private func savePair() async {
        if editor.editing {
            guard let body = editor.patchBody() else { return }
            if let err = await model.updatePair(symbol: editor.symbol, body: body) {
                editor.failure = err
                return
            }
        } else {
            guard let body = editor.writeBody() else { return }
            if let err = await model.addPair(body) {
                editor.failure = err
                return
            }
        }
        sheet = nil
    }

    private func deletePair() async {
        if let err = await model.deletePair(symbol: editor.symbol) {
            editor.failure = err
            return
        }
        sheet = nil
    }

    private func order(_ pair: BinancePair, side: BinanceSide) async {
        let done = side == .long ? BinanceMessages.orderedLong : BinanceMessages.orderedShort
        await model.order(BinanceOrderRequest(symbol: pair.symbol, side: side), done: done)
    }

    private func orderResetKey(_ pair: BinancePair) -> AnyHashable {
        "\(pair.symbol)|\(model.writesBlocked)|\(model.state?.observedAt ?? 0)"
    }

    private func toggleDetails(_ id: String) {
        if expandedPositions.contains(id) { expandedPositions.remove(id) } else { expandedPositions.insert(id) }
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
