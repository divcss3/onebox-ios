import OneBoxDesign
import SwiftUI

/// StatusBadgeView 是一条举报的状态：色点加一个词（待提交、正在提交、审核通过……），词本身就说明状态。
struct StatusBadgeView: View {
    let status: String

    @ScaledMetric(relativeTo: .subheadline) private var dotSize = 8.0

    var body: some View {
        let look = WeizhangFormat.describeStatus(status)
        HStack(spacing: Spacing.sm) {
            Circle()
                .fill(look.tone.dotColor)
                .frame(width: dotSize, height: dotSize)
                .accessibilityHidden(true)
            Text(look.label)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(look.tone.textColor)
        }
        .accessibilityElement(children: .combine)
    }
}
