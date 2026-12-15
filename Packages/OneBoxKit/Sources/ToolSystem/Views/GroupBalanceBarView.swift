import OneBoxCore
import OneBoxDesign
import SwiftUI

/// GroupBalanceBarView 是设置组顶部的余额卡，对齐 Web `GroupBalance.vue`：
/// 上面整行宽是余额（还没查到是「正在查询…」，没查成是原因），中间是明细，最下面一行左边是查询时间、右边是刷新。
/// 它自己就是一张卡片，不放进别的卡片里：卡片里再套一块灰底，文字在手机上要往里缩两层，一句提示就折成两行；
/// 刷新也不挤在第一行的右边，免得它占去的宽度把那句提示折行。
struct GroupBalanceBarView: View {
    let model: BalanceModel
    let groupID: String

    var body: some View {
        SystemFormCard {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                headline
                details
                footer
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.balance.\(groupID)")
    }

    /// amount 是有金额可显示的回答：服务商答上了（不是失败），也查到了数字。
    private var amount: (view: BalancePayload, primary: String)? {
        guard let view = model.view, view.state != .failed else { return nil }
        let primary = BalancePresentation.primaryValue(in: view.items)
        return primary.isEmpty ? nil : (view, primary)
    }

    // MARK: 余额与提示

    @ViewBuilder
    private var headline: some View {
        if let amount {
            Text(amount.primary)
                .font(Typography.display)
                .foregroundStyle(.ink)
                .accessibilityIdentifier("system.balance.\(groupID).item.\(primaryLabel(in: amount.view.items))")
        } else if let view = model.view {
            Text(view.message)
                .font(Typography.rowDetail)
                .foregroundStyle(view.state == .failed ? Color.danger : Color.inkSoft)
                .accessibilityIdentifier("system.balance.\(groupID).message")
        } else if let failure = model.failure {
            Text(failure)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .accessibilityIdentifier("system.balance.\(groupID).failure")
        } else if model.isLoading {
            Text(SystemMessages.balanceLoading)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("system.balance.\(groupID).loading")
        }
    }

    /// details 是金额下面的明细与补充说明；没有金额（失败、没设 Key）时那句话已经是上面的主行，不再重复。
    @ViewBuilder
    private var details: some View {
        if let amount {
            secondaryLines(BalancePresentation.secondarySegments(groupID: groupID, items: amount.view.items))
            if !amount.view.message.isEmpty {
                Text(amount.view.message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.balance.\(groupID).message")
            }
        }
    }

    /// secondaryLines 把明细排成一行；一行放不下就一段一行，免得把「赠送」这样的词拆在两行。
    @ViewBuilder
    private func secondaryLines(_ segments: [String]) -> some View {
        if !segments.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text(segments.joined(separator: "\u{3000}"))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        Text(segment)
                    }
                }
            }
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
        }
    }

    // MARK: 时间与刷新

    private var footer: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            if let view = model.view, !view.checkedAt.isEmpty {
                Text(Format.dateTime(view.checkedAt))
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.balance.\(groupID).time")
            }
            Spacer(minLength: Spacing.sm)
            refreshButton
        }
    }

    /// refreshButton 的符号在 44 pt 宽的按钮正中偏左，贴着卡片右边看起来比左边的文字缩进得多；
    /// 向右挪出卡片的内边距，让符号与左边文字的缩进大致相同，点按区域仍在卡片之内。
    private var refreshButton: some View {
        OneBoxButton(
            "", systemImage: "arrow.clockwise", variant: .plain, size: .small, isLoading: model.isLoading
        ) {
            Task { await model.refresh() }
        }
        .padding(.trailing, -Spacing.md)
        .accessibilityLabel(SystemMessages.refreshBalanceLabel(model.title))
        .accessibilityIdentifier("system.balance.\(groupID).refresh")
    }

    private func primaryLabel(in items: [BalanceEntry]) -> String {
        items.first { $0.label == "总余额" || $0.label == "剩余额度" }?.label ?? items.first?.label ?? "总余额"
    }
}
