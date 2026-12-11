import OneBoxDesign
import SwiftUI

/// TpAdjusterView 是「调整止盈价」：一根滑块在现价上下 0.2 到 10 美元之间选价，再点「改止盈价」把止盈单改挂过去。
/// 改止盈价只是把已有的止盈单挪个位置，不会开出新的仓位，所以按钮是一步的。
/// 旧版云服务不回这一项、还没有行情、没有价格可选的时候，不摆滑块，只说明原因。
struct TpAdjusterView: View {
    let form: BinanceTpForm
    let busy: BinanceBusy?
    @Binding var picked: Int?
    let identifier: String
    let onSet: @MainActor (BinanceTpRequest) -> Void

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
            case .adjusting(let range): adjusting(range)
            }
        }
    }

    private func note(_ text: String, key: String) -> some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .accessibilityIdentifier("\(identifier).\(key)")
    }

    private func adjusting(_ range: BinanceTakeProfit.PriceRange) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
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
            OneBoxButton(form.applyTitle, variant: .secondary, size: .small, isLoading: busy == .tp) {
                if let request = form.request() { onSet(request) }
            }
            .disabled(!form.isReady)
            .accessibilityIdentifier("\(identifier).apply")
            if let reason = form.reason, !reason.isEmpty {
                Text(reason)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).reason")
            }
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
