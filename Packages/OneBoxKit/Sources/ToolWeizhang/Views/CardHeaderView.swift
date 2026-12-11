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
            .font(.title3.weight(.semibold))
            .foregroundStyle(.ink)
            .accessibilityIdentifier("\(idPrefix).plate")
        let typeText = Text(type)
            .font(.body)
            .foregroundStyle(.inkSoft)
        let badge = StatusBadgeView(status: status)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                plateText
                typeText
                Spacer(minLength: 8)
                badge
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    plateText
                    typeText
                }
                badge
            }
            VStack(alignment: .leading, spacing: 4) {
                plateText
                typeText
                badge
            }
        }
    }
}
