import OneBoxDesign
import SwiftUI

/// RecordCardView 是上游举报记录里的一张卡片：版式与待提交的举报卡片一致，信息主要来自上游。
/// 「详情」要本地的视频与截图，对不上本地举报（`local`）就不给。
struct RecordCardView: View {
    let record: WeizhangRecordItem
    /// onView 是点了「详情」。
    let onView: () -> Void

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 8) {
                CardHeaderView(
                    plate: record.carNum, type: record.reportTypeLabel, status: record.status,
                    idPrefix: "weizhang.record.\(record.id)")
                Text(WeizhangPresentation.whereLine(for: record))
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("weizhang.record.\(record.id).where")
                if !record.description.isEmpty {
                    Text(record.description)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .lineLimit(2)
                        .accessibilityIdentifier("weizhang.record.\(record.id).description")
                }
                if !record.reportTime.isEmpty {
                    Text(WeizhangMessages.reportedAt(record.reportTime))
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("weizhang.record.\(record.id).reported")
                }
                let numbers = WeizhangPresentation.numbersLine(for: record)
                if !numbers.isEmpty {
                    Text(numbers)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.inkMuted)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("weizhang.record.\(record.id).numbers")
                }
                if !record.failureReason.isEmpty {
                    Text(WeizhangMessages.failureReason(record.failureReason))
                        .font(.subheadline)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("weizhang.record.\(record.id).reason")
                }
                if record.local != nil {
                    OneBoxButton(
                        WeizhangMessages.viewDetail, systemImage: "eye", variant: .plain, size: .small, action: onView
                    )
                    .accessibilityLabel(WeizhangMessages.viewDetailLabel(plate: record.carNum))
                    .accessibilityIdentifier("weizhang.record.\(record.id).view")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 8)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.record.\(record.id)")
    }
}
