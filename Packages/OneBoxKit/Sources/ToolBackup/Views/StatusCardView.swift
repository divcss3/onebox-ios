import OneBoxCore
import OneBoxDesign
import SwiftUI

/// StatusCardView 是页面顶上的状态卡：一句话说明现在怎么样、备份的节奏、上次成功的时间，下面是整行可点的「立即备份」与「断开连接」。
struct StatusCardView: View {
    let status: BackupStatus
    let busy: BackupViewModel.Action?
    let canRun: Bool
    let onRun: @MainActor @Sendable () -> Void
    /// onAskDisconnect 只是请求确认：真正断开要等页面上的确认框点了「断开连接」。
    let onAskDisconnect: @MainActor @Sendable () -> Void

    @ScaledMetric(relativeTo: .title2) private var dotSize = 10.0

    var body: some View {
        let headline = status.headline
        GroupedSection {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .center, spacing: Spacing.sm) {
                    Circle()
                        .fill(headline.tone.dotColor)
                        .frame(width: dotSize, height: dotSize)
                        .accessibilityHidden(true)
                    Text(headline.text)
                        .font(Typography.title)
                        .foregroundStyle(.ink)
                        .accessibilityIdentifier("backup.headline")
                }
                Text(status.detail())
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("backup.detail")
                if let lastGood = status.lastGood {
                    Text(BackupMessages.lastGood(Format.dateTime(lastGood.startedAt)))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("backup.lastGood")
                }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)

            GroupedButtonRow(
                BackupMessages.runNow, systemImage: "icloud.and.arrow.up", isLoading: busy == .run, action: onRun
            )
            .disabled(!canRun)
            .accessibilityIdentifier("backup.run")
            if status.canDisconnect {
                GroupedButtonRow(
                    BackupMessages.disconnect, systemImage: "icloud.slash", tone: .danger,
                    isLoading: busy == .disconnect, action: onAskDisconnect
                )
                .disabled(busy != nil && busy != .disconnect)
                .accessibilityIdentifier("backup.disconnect")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.statusCard")
    }
}
