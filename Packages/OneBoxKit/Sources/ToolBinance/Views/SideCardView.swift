import OneBoxDesign
import SwiftUI

/// BinanceActionHandlers 是方向卡上五件下单类操作交给页面去做的入口。
struct BinanceActionHandlers {
    let open: @MainActor (BinanceOpenRequest) -> Void
    let add: @MainActor (BinanceAddRequest) -> Void
    let cancel: @MainActor (BinanceCancelRequest) -> Void
    let setTp: @MainActor (BinanceTpRequest) -> Void
    let close: @MainActor (BinanceCloseRequest) -> Void
}

/// SideCardView 是一个方向（多头或空头）的卡片。有持仓：标题（右侧是浮动盈亏）加横贯整张卡片的盈亏进度条，其余（含加仓、改止盈价与一键平仓）都折进「详情与加仓」；
/// 没有持仓：标题是「开仓」，下面是开仓表单，或只有挂单时标题是「挂单中」、下面是那张挂单。账户是双向持仓，两个方向互相独立。
/// 表单里填的数量与金额存在这张卡片上，而不是折叠的内容里：收起再展开不该丢掉填到一半的东西（Web 的折叠只是藏起来）。
struct SideCardView: View {
    let state: BinanceState
    let side: BinanceSide
    let busy: BinanceBusy?
    let handlers: BinanceActionHandlers

    @State private var draft = BinanceOrderDraft()
    @State private var picked: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var identifier: String { "binance.side.\(side.rawValue)" }
    private var presentation: BinanceSidePresentation { BinanceSidePresentation(side: side, state: state) }
    private var form: BinanceOrderForm { BinanceOrderForm(state: state, side: side, busy: busy, draft: draft) }
    private var tpForm: BinanceTpForm? {
        state[side].position.map {
            BinanceTpForm(
                position: $0, last: state.market?.last, verdict: state[side].actions.tp,
                closeVerdict: state[side].actions.close, busy: busy, picked: picked)
        }
    }

    /// FormIdentity 说明现在摆的是哪一张表单：有没有持仓、有没有挂单、持仓是不是别处开的。
    /// 换了一张就是另一张表单，从头来，免得把上一张的数量带到这一张；Web 里它们是不同的组件实例。
    private struct FormIdentity: Equatable {
        let hasPosition: Bool
        let hasEntry: Bool
        let isUnmanaged: Bool
    }

    private var formIdentity: FormIdentity {
        FormIdentity(
            hasPosition: presentation.position != nil, hasEntry: presentation.entry != nil,
            isUnmanaged: presentation.position?.isUnmanaged ?? false)
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                if let position = presentation.position {
                    if let gauge = position.gauge {
                        GaugeBarView(gauge: gauge)
                            .accessibilityIdentifier("\(identifier).gauge")
                    }
                    // 折叠起来之后，排着队的加仓单也不能从眼前消失。
                    if let note = presentation.entryNote {
                        Text(note)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("\(identifier).entryNote")
                    }
                    details(position)
                } else if let entry = presentation.entry {
                    entryPanel(entry)
                } else {
                    orderForm
                }
            }
        }
        // 账户能开的数量变少了、张数变少了：滑块的位置不能停在新的范围之外。
        .onChange(of: form.maxQty) { fit() }
        .onChange(of: form.maxProfit) { fit() }
        .onChange(of: formIdentity) { draft = BinanceOrderDraft() }
        // 止盈单自己挪了（改成功，或加仓成交后重算）：拖出来的价格已经过时，回到跟着止盈单走。
        .onChange(of: tpForm?.placed) { picked = nil }
    }

    private func fit() {
        let form = form
        draft.fit(maxQty: form.maxQty, maxProfit: form.maxProfit)
    }

    @ViewBuilder private var header: some View {
        if let position = presentation.position, !dynamicTypeSize.isAccessibilitySize {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
                title
                Spacer(minLength: Spacing.sm)
                pnl(position)
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title
                if let position = presentation.position { pnl(position) }
            }
        }
    }

    private var title: some View {
        Text(presentation.title)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("\(identifier).title")
    }

    private func pnl(_ position: BinancePositionPresentation) -> some View {
        Text(position.pnl)
            .font(Typography.title)
            .monospacedDigit()
            .foregroundStyle(position.pnlTone.color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier("\(identifier).pnl")
    }

    private func entryPanel(_ entry: BinanceEntryPresentation) -> some View {
        EntryPanelView(
            entry: entry, side: side, cancel: state[side].actions.cancel, busy: busy, identifier: "\(identifier).entry",
            onCancel: handlers.cancel)
    }

    private var orderForm: some View {
        OrderFormView(form: form, draft: $draft, identifier: "\(identifier).order", onOrder: submit)
    }

    private func submit(_ request: BinanceOrderRequest) {
        switch request {
        case .open(let request): handlers.open(request)
        case .add(let request): handlers.add(request)
        }
    }

    private func details(_ position: BinancePositionPresentation) -> some View {
        DisclosureSection(identifier: "\(identifier).details") { _ in
            Text(BinanceMessages.detailsTitle)
                .font(Typography.rowTitle)
                .foregroundStyle(.ink)
        } content: {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                PositionDetailsView(position: position, identifier: "\(identifier).details")
                // 不是 OneBox 开的持仓没有云服务的止盈单可调：详情里已经说明了。
                if !position.isUnmanaged, let tpForm {
                    Divider()
                    TpAdjusterView(
                        form: tpForm, busy: busy, picked: $picked, identifier: "\(identifier).tp",
                        onSet: handlers.setTp, onClose: handlers.close)
                }
                Divider()
                if let entry = presentation.entry {
                    heading(BinanceMessages.addPendingTitle(presentation.name))
                    entryPanel(entry)
                } else if let title = presentation.unmanagedTitle {
                    heading(title)
                    if let reason = presentation.unmanagedReason {
                        Text(reason)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("\(identifier).unmanagedReason")
                    }
                } else {
                    heading(BinanceMessages.addTitle(presentation.name))
                    orderForm
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
    }
}
