import OneBoxDesign
import SwiftUI

/// StatusBadgeView 是一次运行或一个账号的结果：色点加一个词（已完成、部分完成、失败……），词本身就说明结果。
struct StatusBadgeView: View {
    let status: String

    @ScaledMetric(relativeTo: .subheadline) private var dotSize = 8.0

    var body: some View {
        let look = RewardsStatus.describe(status)
        HStack(spacing: Spacing.sm) {
            Circle()
                .fill(look.tone.dotColor)
                .frame(width: dotSize, height: dotSize)
                .accessibilityHidden(true)
            Text(look.label)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(look.tone.textColor)
        }
    }
}
