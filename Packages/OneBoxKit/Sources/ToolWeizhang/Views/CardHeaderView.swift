import OneBoxDesign
import SwiftUI

/// CardHeaderView 是举报卡片的头：车牌、举报类型与状态。「待提交」的卡片与上游的举报记录共用它。
/// 放得下就一行；放不下时先让状态换行，再不行三样各占一行（无障碍字号下车牌会被拦腰折断）。
struct CardHeaderView: View {
    let plate: String
    let type: String
    let status: String
    /// idPrefix 是整张卡片的标识符，车牌的标识符是它加 `.plate`。
    let idPrefix: String

    var body: some View {
        let plateText = Text(plate)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityIdentifier("\(idPrefix).plate")
        let typeText = Text(type)
            .font(Typography.rowTitle)
            .foregroundStyle(.inkSoft)
        let badge = StatusBadgeView(status: status)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                plateText
                typeText
                Spacer(minLength: Spacing.sm)
                badge
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    plateText
                    typeText
                }
                badge
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                plateText
                typeText
                badge
            }
        }
    }
}
