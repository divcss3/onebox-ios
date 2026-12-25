import OneBoxDesign
import SwiftUI

/// TrafficView 是流量区：下载、上传、连接数三格，并排一行。
struct TrafficView: View {
    let stats: [ClashStat]

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) { tiles }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("clash.traffic")
    }

    private var tiles: some View {
        ForEach(stats) { StatTileView(stat: $0) }
    }
}

/// StatTileView 是流量区的一格：标题带图标、大号的数、一行备注。
private struct StatTileView: View {
    let stat: ClashStat

    private var symbol: String {
        switch stat.kind {
        case .down: "arrow.down"
        case .up: "arrow.up"
        case .connections: "network"
        }
    }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                    Text(stat.label)
                }
                .font(Typography.caption.weight(.medium))
                .foregroundStyle(.inkSoft)
                // 速率带单位，窄格里放不下就缩一点，不拦腰折断。
                Text(stat.value)
                    .font(Typography.figure)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .accessibilityIdentifier("clash.stat.\(stat.id).value")
                Text(stat.note)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clash.stat.\(stat.id)")
    }
}
