import OneBoxDesign
import SwiftUI

/// OrderFormView 是下单表单：空仓时是数量、止盈金额两根滑块和一个两步下单按钮（开仓）；有持仓时只有数量滑块和按钮（加仓，沿用持仓现在的止盈目标）。
/// 下单会动真钱，所以按钮是两步的：第一次点击把要下的单写全，十秒内再点一下才发出去，改了任何一项就作废。
/// 表单本身没有状态：数量与金额在调用方的草稿里，范围与文字都由 `BinanceOrderForm` 按此刻的状态算。
struct OrderFormView: View {
    let form: BinanceOrderForm
    @Binding var draft: BinanceOrderDraft
    let identifier: String
    let onOrder: @MainActor (BinanceOrderRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            // 挂单价格可以留空：空着就按原来的办法挂（多头挂买一、空头挂卖一）。
            OneBoxTextField(
                BinanceMessages.limitPriceTitle, text: $draft.limitPrice,
                placeholder: BinanceMessages.limitPricePlaceholder, error: form.priceError,
                keyboard: .decimalPad, identifier: "\(identifier).price"
            )
            .disabled(!form.isIdle)
            // 请求在途时滑块停用：没有「改了数量再发一次」的机会。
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
            if !form.isAdding {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SliderHeaderView(title: BinanceMessages.profitTitle) { profitReading }
                    StepSliderView(
                        identifier: "\(identifier).profit", label: BinanceMessages.profitTitle,
                        valueText: form.profitSpeech,
                        value: Binding(get: { form.profit }, set: { draft.profit = form.snapProfit($0) }),
                        range: BinanceOrderForm.profitStep...form.maxProfit, step: BinanceOrderForm.profitStep
                    )
                    .disabled(!form.isIdle)
                }
            }
            if !form.hasQuote {
                Text(BinanceMessages.orderNoQuote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).noQuote")
            }
            // 多头是红、空头是绿（涨红跌绿）：挂单键与确认键同色，按下去之后颜色不变，免得像换了个动作。
            TwoStepButton(
                form.startTitle, confirmTitle: form.confirmTitle, variant: form.side == .long ? .rise : .fall,
                isLoading: !form.isIdle, resetKey: form.confirmKey
            ) {
                onOrder(form.request())
            }
            .disabled(!form.isReady)
            // 能不能下单由云服务说了算（数据过期、已有挂单……）；页面只负责把原因摆出来。
            if !form.verdict.allowed, let reason = form.verdict.reason, !reason.isEmpty {
                Text(reason)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).reason")
            }
        }
    }

    /// emphasized 是读数里加粗的那个数字。
    private func emphasized(_ value: String) -> Text {
        Text(value).font(Typography.rowTitle.weight(.semibold)).foregroundStyle(.ink)
    }

    /// quantityReading 是数量一行的读数：「1 张，最多 3（1 张 = 1 QQQ）」，数字加粗。
    private var quantityReading: some View {
        Text("\(emphasized(form.quantityValue))\(form.quantityTail)")
            .accessibilityIdentifier("\(identifier).qty.value")
    }

    /// profitReading 是止盈金额一行的读数：「5.0 美元」，数字加粗。
    private var profitReading: some View {
        Text("\(emphasized(form.profitValue))\(BinanceMessages.profitUnit)")
            .accessibilityIdentifier("\(identifier).profit.value")
    }
}
