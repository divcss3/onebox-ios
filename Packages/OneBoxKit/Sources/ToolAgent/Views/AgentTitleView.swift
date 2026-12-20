import OneBoxDesign
import SwiftUI

/// AgentTitleView 是导航栏正中的标题：会话的名字。名字太长时在导航栏给它的宽度里截断成一行（两边有操作图标，它不会被挤到别处）。
struct AgentTitleView: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("agent.title")
    }
}
