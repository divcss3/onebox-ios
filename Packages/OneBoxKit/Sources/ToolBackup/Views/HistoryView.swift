import OneBoxCore
import OneBoxDesign
import SwiftUI

/// RunBadgeView 是一次备份的结果：色点加一个词（成功、部分成功、失败），词本身就说明结果。
struct RunBadgeView: View {
    let status: String

    @ScaledMetric(relativeTo: .subheadline) private var dotSize = 8.0

    var body: some View {
        let look = BackupFormat.describeRun(status)
        HStack(spacing: Spacing.xs) {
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

/// RunRowView 是历史里的一条：开始时间与触发方式、结果、摘要，失败时还有原因。一条是「备份记录」那个分组里的一行。
struct RunRowView: View {
    let run: RunRecord

    private var trigger: String { BackupMessages.triggerLabel(run.trigger) }

    private var startedAt: some View {
        Text(Format.dateTime(run.startedAt))
            .font(Typography.rowTitle.weight(.semibold))
            .foregroundStyle(.ink)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // 无障碍字号下一行放不下时，时间、触发方式、结果各占一行：时间串被拦腰折断没法读。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    HStack(spacing: 0) {
                        startedAt
                        Text(" · \(trigger)").font(Typography.rowTitle).foregroundStyle(.inkSoft)
                    }
                    Spacer(minLength: Spacing.sm)
                    RunBadgeView(status: run.status)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    startedAt
                    Text(trigger).font(Typography.rowTitle).foregroundStyle(.inkSoft)
                    RunBadgeView(status: run.status)
                }
            }
            Text(BackupFormat.summarizeRun(run))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            if let error = run.error, !error.isEmpty {
                Text(error)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("backup.history.error")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 朗读时的焦点框要盖住整行（含边距），而不只是文字所在的那一块。
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("backup.history.\(run.id)")
    }
}
