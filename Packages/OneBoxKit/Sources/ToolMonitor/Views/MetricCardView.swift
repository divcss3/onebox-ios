import OneBoxDesign
import SwiftUI

/// MetricCardView 是概览里的一张卡，对应 Web 的 `MetricCard.vue`：图标加标题，中间是最醒目的数字与进度条，底部几行「名称：数值」。
struct MetricCardView<Content: View>: View {
    let title: String
    /// symbol 是 SF Symbol 的名字（Web 用的是 lucide 的同类图标）。
    let symbol: String
    let facts: [MetricFact]
    let identifier: String
    private let content: Content

    init(
        title: String, symbol: String, facts: [MetricFact], identifier: String,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.symbol = symbol
        self.facts = facts
        self.identifier = identifier
        self.content = content()
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: symbol)
                }
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.inkSoft)
                .accessibilityAddTraits(.isHeader)
                content
                if !facts.isEmpty {
                    Divider()
                    VStack(spacing: Spacing.sm) {
                        ForEach(facts) { FactRowView(label: $0.label, value: $0.value) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// FactRowView 是一行「名称：数值」：名称在左、数值靠右；字号放大后一行放不下，改成名称在上、数值在下。
struct FactRowView: View {
    let label: String
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(label).foregroundStyle(.inkSoft)
                Spacer(minLength: Spacing.sm)
                valueText.multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(label).foregroundStyle(.inkSoft)
                valueText
            }
        }
        .font(Typography.rowDetail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var valueText: some View {
        Text(value)
            .monospacedDigit()
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// figure 是卡片里最醒目的大数字：一行写完，放不下就缩一点，不拦腰折断。
    func figure() -> some View {
        font(Typography.display)
            .foregroundStyle(.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}
