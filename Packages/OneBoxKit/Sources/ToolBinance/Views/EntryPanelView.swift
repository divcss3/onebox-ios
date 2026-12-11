import OneBoxDesign
import SwiftUI

/// EntryPanelView 是挂着的开仓或加仓单：一句话（方向、数量、挂单价、成交进度、挂了多久），核实中与排队的说明，
/// 以及「撤销挂单」。撤单只会减少风险，所以是一步的；它只撤这个方向的单，持仓和止盈单、另一个方向都不受影响。
struct EntryPanelView: View {
    let entry: BinanceEntryPresentation
    let side: BinanceSide
    /// cancel 是云服务对「撤单」的回答：不能撤时它的原因摆在按钮下面。
    let cancel: BinanceAction
    let busy: BinanceBusy?
    let identifier: String
    let onCancel: @MainActor (BinanceCancelRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(entry.line)
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("\(identifier).line")
                if entry.isVerifying {
                    Text(BinanceMessages.verifying)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.warning)
                        .accessibilityIdentifier("\(identifier).verifying")
                }
                Text(BinanceMessages.queueNote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).note")
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                OneBoxButton(BinanceMessages.cancelEntry, variant: .secondary, isLoading: busy == .cancel) {
                    onCancel(BinanceCancelRequest(side: side))
                }
                .disabled(!cancel.allowed || busy != nil)
                .accessibilityIdentifier("\(identifier).cancel")
                if !cancel.allowed, let reason = cancel.reason, !reason.isEmpty {
                    Text(reason)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("\(identifier).cancelReason")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
