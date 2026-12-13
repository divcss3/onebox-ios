import OneBoxDesign
import SwiftUI

/// TpAdjusterView 是「调整止盈价」与「一键平仓」：一根滑块在现价上下 0.2 到 10 美元之间选价，再点「改止盈价」把止盈单改挂过去；
/// 「一键平仓」紧挨着它，不靠滑块，立刻在离现价 0.1 美元的地方挂一张只挂不吃的平仓单。
/// 改止盈价只是把已有的止盈单挪个位置，不会开出新的仓位；一键平仓挂的是平仓单，价格由云服务定，页面不选价，所以两个按钮都是一步的。
/// 旧版云服务不回这一项、还没有行情、没有价格可选的时候，不摆滑块，只说明原因。
struct TpAdjusterView: View {
    let form: BinanceTpForm
    let busy: BinanceBusy?
    @Binding var picked: Int?
    let identifier: String
    let onSet: @MainActor (BinanceTpRequest) -> Void
    let onClose: @MainActor (BinanceCloseRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if let notice = form.notice {
                Text(notice.text)
                    .font(Typography.rowDetail)
                    .foregroundStyle(notice.isFailure ? .danger : .warning)
                    .accessibilityIdentifier("\(identifier).notice")
            }
            switch form.mode {
            case .outdated: note(BinanceMessages.tpOutdated, key: "outdated")
            case .noQuote: note(BinanceMessages.tpNoQuote, key: "noQuote")
            case .noRange: note(BinanceMessages.tpNoRange, key: "noRange")
            case .adjusting(let range): slider(range)
            }
            // 两个按钮一行放不下就折行：改止盈价之后按钮上写着新的价格，字会变长。
            WrapLayout(spacing: Spacing.sm, lineSpacing: Spacing.sm) {
                if form.range != nil {
                    OneBoxButton(form.applyTitle, variant: .secondary, size: .small, isLoading: busy == .tp) {
                        if let request = form.request() { onSet(request) }
                    }
                    .disabled(!form.isReady)
                    .accessibilityIdentifier("\(identifier).apply")
                }
                if form.showsClose {
                    OneBoxButton(
                        BinanceMessages.closeNow, variant: .secondary, size: .small, isLoading: busy == .close
                    ) {
                        if let request = form.closeRequest() { onClose(request) }
                    }
                    .disabled(!form.isCloseReady)
                    .accessibilityIdentifier("\(identifier).close")
                }
            }
            if form.closeOutdated {
                Text(BinanceMessages.closeOutdated)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).closeOutdated")
            } else if let reason = form.reason {
                Text(reason)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).reason")
            }
        }
    }

    private func note(_ text: String, key: String) -> some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("\(identifier).\(key)")
    }

    private func slider(_ range: BinanceTakeProfit.PriceRange) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SliderHeaderView(title: BinanceMessages.tpTitle) { reading }
            StepSliderView(
                identifier: identifier, label: BinanceMessages.tpTitle,
                valueText: BinanceFormat.price(Double(form.at) / 100),
                value: Binding(
                    get: { Double(form.at) / 100 },
                    set: { picked = BinanceTakeProfit.toCents($0) }),
                range: Double(range.lo) / 100...Double(range.hi) / 100, step: BinanceTakeProfit.step
            )
            .disabled(!form.isAllowed || !form.isIdle)
            HStack {
                Text(form.loText).accessibilityIdentifier("\(identifier).lo")
                Spacer(minLength: Spacing.sm)
                Text(form.hiText).accessibilityIdentifier("\(identifier).hi")
            }
            .font(Typography.caption)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
        }
    }

    /// reading 是滑块上方的读数：没拖过写止盈单现在的价格；拖过写选中的价格与它离现价多远。
    private var reading: some View {
        Group {
            if form.hasPicked {
                Text("\(Text(form.pickedPrice).font(.body.weight(.semibold)).foregroundStyle(.ink))（\(form.gapText)）")
            } else {
                Text(form.currentText)
            }
        }
        .accessibilityIdentifier("\(identifier).value")
    }
}
