import OneBoxCore
import OneBoxDesign
import SwiftUI

/// EventsView 是折叠的「最近的事件」：云服务替用户做了什么都写在这里，新的在前。
/// 标题是分组外的一行小字加箭头，展开后是一个分组，一件事一行。
struct EventsView: View {
    let events: [BinanceEvent]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        DisclosureSection(identifier: "binance.events", headerInset: Spacing.lg) { _ in
            GroupedHeader(BinanceMessages.eventsTitle)
        } content: {
            GroupedSection {
                ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                    row(event, index: index)
                }
            }
        }
    }

    @ViewBuilder private func row(_ event: BinanceEvent, index: Int) -> some View {
        let time = Format.clock(Date(timeIntervalSince1970: Double(event.at) / 1000))
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    timeText(time)
                    messageText(event.message)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    timeText(time)
                    messageText(event.message)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("binance.event.\(index)")
    }

    private func timeText(_ text: String) -> some View {
        Text(text)
            .font(Typography.rowDetail)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
    }

    private func messageText(_ text: String) -> some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
