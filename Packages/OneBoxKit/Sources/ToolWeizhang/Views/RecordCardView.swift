import OneBoxDesign
import SwiftUI

/// RecordCardView 是上游举报记录里的一组：版式与待提交的举报一致，信息主要来自上游。
/// 「详情」要本地的视频与截图，对不上本地举报（`local`）就不给。
struct RecordCardView: View {
    let record: WeizhangRecordItem
    /// onView 是点了「详情」。
    let onView: () -> Void

    var body: some View {
        GroupedSection {
            summary
            if record.local != nil {
                GroupedActionStrip([
                    GroupedAction(
                        id: "weizhang.record.\(record.id).view", title: WeizhangMessages.viewDetail,
                        systemImage: "eye", accessibilityLabel: WeizhangMessages.viewDetailLabel(plate: record.carNum)
                    ) { onView() }
                ])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.record.\(record.id)")
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeaderView(
                plate: record.carNum, type: record.reportTypeLabel, status: record.status,
                idPrefix: "weizhang.record.\(record.id)")
            Text(WeizhangPresentation.whereLine(for: record))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.record.\(record.id).where")
            if !record.description.isEmpty {
                Text(record.description)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(2)
                    .accessibilityIdentifier("weizhang.record.\(record.id).description")
            }
            if !record.reportTime.isEmpty {
                Text(WeizhangMessages.reportedAt(record.reportTime))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.record.\(record.id).reported")
            }
            let numbers = WeizhangPresentation.numbersLine(for: record)
            if !numbers.isEmpty {
                Text(numbers)
                    .font(Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(.inkMuted)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("weizhang.record.\(record.id).numbers")
            }
            if !record.failureReason.isEmpty {
                Text(WeizhangMessages.failureReason(record.failureReason))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("weizhang.record.\(record.id).reason")
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
