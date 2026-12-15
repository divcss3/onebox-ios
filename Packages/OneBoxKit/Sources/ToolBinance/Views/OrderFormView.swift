import OneBoxDesign
import SwiftUI

/// OrderFormView 是下单表单：标题行（含挂单价格）、数量滑块与两步下单按钮。有持仓时只有数量与按钮（加仓）。
/// 下单会动真钱，所以按钮是两步的：第一次点击进入确认态，十秒内再点一下才发出去，改了任何一项就作废。
/// 表单本身没有状态：数量与价格在调用方的草稿里，范围与文字都由 `BinanceOrderForm` 按此刻的状态算。
struct OrderFormView: View {
    let form: BinanceOrderForm
    @Binding var draft: BinanceOrderDraft
    let identifier: String
    let onOrder: @MainActor (BinanceOrderRequest) -> Void

    @State private var showsLimitPrice = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            formTitleRow
            VStack(alignment: .leading, spacing: Spacing.xs) {
                SliderHeaderView(title: BinanceMessages.quantity) { quantityReading }
                StepSliderView(
                    identifier: "\(identifier).qty", label: BinanceMessages.quantity,
                    valueText: form.quantityValue + " " + BinanceMessages.lots,
                    value: Binding(get: { form.qty }, set: { draft.qty = form.snapQty($0) }),
                    range: BinanceQuantity.minimum...form.maxQty, step: BinanceQuantity.step
                )
                .disabled(!form.hasRoom || !form.isIdle)
            }
            if !form.hasQuote {
                Text(BinanceMessages.orderNoQuote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).noQuote")
            }
            TwoStepButton(
                form.startTitle, confirmTitle: form.confirmTitle, variant: form.side == .long ? .rise : .fall,
                isLoading: !form.isIdle, resetKey: form.confirmKey
            ) {
                onOrder(form.request())
                draft.limitPrice = ""
            }
            .disabled(!form.isReady)
            if !form.verdict.allowed, let reason = form.verdict.reason, !reason.isEmpty {
                Text(reason)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).reason")
            }
        }
        .sheet(isPresented: $showsLimitPrice) {
            LimitPriceSheet(
                text: $draft.limitPrice, identifier: "\(identifier).price", isIdle: form.isIdle
            )
            .sheetDetents([.medium])
        }
    }

    private var formTitleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(form.formTitle)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("\(identifier).title")
            Spacer(minLength: Spacing.sm)
            if let label = form.limitPriceLabel {
                Text(label)
                    .font(Typography.rowDetail.weight(.semibold))
                    .foregroundStyle(Token.accent)
                    .monospacedDigit()
                    .accessibilityIdentifier("\(identifier).price.value")
            }
            Button {
                showsLimitPrice = true
            } label: {
                Image(systemName: "tag")
                    .font(Typography.rowTitle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Token.link)
            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
            .accessibilityLabel(BinanceMessages.limitPriceTitle)
            .accessibilityIdentifier("\(identifier).price.open")
            .disabled(!form.isIdle)
        }
    }

    private func emphasized(_ value: String) -> Text {
        Text(value).font(Typography.rowTitle.weight(.semibold)).foregroundStyle(.ink)
    }

    /// quantityReading 是数量一行的读数：「1 个，最多 3」，数字加粗。
    private var quantityReading: some View {
        Text("\(emphasized(form.quantityValue))\(form.quantityTail)")
            .accessibilityIdentifier("\(identifier).qty.value")
    }
}

/// LimitPriceSheet 配置挂单价格：留空则按盘口默认价挂单。
/// 版式同基金的表单弹层：画布底上一张放输入框的卡片，内容靠上排，「完成」在导航栏右上角。
/// 弹层只有半屏，数字键盘一起来就盖掉下半截：内容居中会落在键盘下面，输入框下面再排一行按钮也会被盖住，
/// 所以只留一个输入框，清除键放在框里，确认放在键盘够不着的导航栏。
/// 标题已经写了「挂单价格」，输入框不再重复标签，留空的含义写在占位里。
private struct LimitPriceSheet: View {
    @Binding var text: String
    let identifier: String
    let isIdle: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    private var error: String? { BinanceEntryPrice.error(for: draft) }
    private var canClear: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                OneBoxCard {
                    OneBoxTextField(
                        BinanceMessages.limitPriceTitle, text: $draft,
                        placeholder: BinanceMessages.limitPricePlaceholder, error: error,
                        keyboard: .decimalPad, showsLabel: false, identifier: "\(identifier).field",
                        suffix: { clearButton }
                    )
                    .disabled(!isIdle)
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(BinanceMessages.limitPriceTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(BinanceMessages.limitPriceDone) {
                        text = draft
                        dismiss()
                    }
                    .disabled(error != nil || !isIdle)
                    .accessibilityIdentifier("\(identifier).done")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).sheet")
        .onAppear { draft = text }
    }

    /// clearButton 是框内右侧的清除键，框里有字才出现：和系统输入框里的 ⓧ 一样，一点就清空。
    @ViewBuilder
    private var clearButton: some View {
        if canClear {
            Button {
                draft = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Token.inkMuted)
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!isIdle)
            .accessibilityLabel(BinanceMessages.limitPriceClear)
            .accessibilityIdentifier("\(identifier).clear")
        }
    }
}
