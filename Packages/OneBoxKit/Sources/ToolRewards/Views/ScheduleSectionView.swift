import OneBoxDesign
import SwiftUI

/// ScheduleSectionView 是「定时运行」一组：一整行写着现在的计划，点它打开修改的弹层；
/// 容器自带固定时刻的定时（旧版）时，下面多一句怎么换成这里的计划。
/// 文字与「修改」的入口是同一个按钮，旁白读出计划，再提示「修改定时运行」。
struct ScheduleSectionView: View {
    let schedule: Schedule
    /// onEdit 打开定时运行的修改弹层，由页面负责呈现。
    let onEdit: () -> Void

    var body: some View {
        GroupedSection {
            Button(action: onEdit) {
                GroupedRow(
                    RewardsMessages.scheduleTitle, subtitle: RewardsPresentation.scheduleText(schedule),
                    systemImage: "calendar.badge.clock", showsChevron: true)
            }
            .buttonStyle(.groupedRow)
            .accessibilityHint(RewardsMessages.editSchedule)
            .accessibilityIdentifier("rewards.schedule.edit")
            let legacy = RewardsPresentation.legacyNote(schedule)
            if !legacy.isEmpty {
                StaleNote(legacy, systemImage: "exclamationmark.triangle", identifier: "rewards.legacy")
                    .padding(Spacing.lg)
            }
        }
    }
}
