import OneBoxDesign
import SwiftUI

/// TaskListView 是账号最近一次运行的任务明细：没做完的在前，做完的在后，账号没有与脚本不处理的再折一层，
/// 最后是打卡卡片。这里从不用红色：没做完是提醒，不是出错。
struct TaskListView: View {
    let presentation: AccountPresentation
    /// identifier 是这个账号的标识前缀，界面测试用它找行。
    let identifier: String

    private var listed: [TaskLine] { presentation.groups.incomplete + presentation.groups.completed }
    private var otherCount: Int { presentation.groups.other.reduce(0) { $0 + $1.count } }
    private var hasTasks: Bool { !listed.isEmpty || !presentation.groups.other.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if hasTasks { tasksSection }
            if !presentation.punchCards.isEmpty { punchSection }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).tasks")
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    heading
                    Spacer(minLength: Spacing.sm)
                    summary
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    heading
                    summary
                }
            }
            ForEach(listed) { line in
                taskRow(line)
            }
            if !presentation.groups.other.isEmpty {
                DisclosureSection(identifier: "\(identifier).other") { _ in
                    Text(RewardsMessages.otherFold(count: otherCount))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .multilineTextAlignment(.leading)
                } content: {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        ForEach(presentation.groups.other) { line in
                            otherRow(line)
                        }
                    }
                }
            }
        }
    }

    private var heading: some View {
        Text(presentation.heading)
            .font(Typography.rowDetail.weight(.semibold))
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var summary: some View {
        if !presentation.taskSummary.isEmpty {
            Text(presentation.taskSummary)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("\(identifier).tasks.summary")
        }
    }

    /// taskRow 是没做完或做完的一行：图标之外，旁白先说状态（未完成、已完成）。
    private func taskRow(_ line: TaskLine) -> some View {
        let incomplete = line.category == .incomplete
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: incomplete ? "exclamationmark.circle" : "checkmark.circle")
                .foregroundStyle(incomplete ? Color.warning : Color.success)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                taskText(line, showsNote: false)
                    .font(Typography.rowDetail)
                if !line.hint.isEmpty {
                    Text(line.hint)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowLabel(line))
        .accessibilityIdentifier("\(identifier).task.\(line.category.rawValue)")
    }

    private func otherRow(_ line: TaskLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: "minus.circle")
                .foregroundStyle(.inkMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                taskText(line, showsNote: true)
                    .font(Typography.rowDetail)
                if !line.hint.isEmpty {
                    Text(line.hint)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifier).task.\(line.category.rawValue)")
    }

    /// taskText 写一行任务：名字加粗，设备、标题、次数、点数依次接在后面。
    private func taskText(_ line: TaskLine, showsNote: Bool) -> Text {
        var text = AttributedString()
        text.append(line.name, color: .ink, weight: .medium)
        if !line.device.isEmpty { text.append(" · \(line.device)", color: .inkSoft) }
        if !line.title.isEmpty { text.append(" · \(line.title)", color: .inkSoft) }
        if line.count > 1 { text.append(" ×\(line.count)", color: .inkSoft) }
        if showsNote { text.append(" · \(line.note)", color: .inkSoft) }
        if (line.points ?? 0) > 0 { text.append(" · \(RewardsFormat.gain(line.points)) 分", color: .success) }
        return Text(text)
    }

    /// rowLabel 是旁白读的整行：状态在前，再是名字与细节，最后是缘由。
    private func rowLabel(_ line: TaskLine) -> String {
        var parts = [line.name]
        if !line.device.isEmpty { parts.append(line.device) }
        if !line.title.isEmpty { parts.append(line.title) }
        if line.count > 1 { parts.append("×\(line.count)") }
        if (line.points ?? 0) > 0 { parts.append("\(RewardsFormat.gain(line.points)) 分") }
        var label = "\(line.note)：" + parts.joined(separator: "，")
        if !line.hint.isEmpty { label += "，" + line.hint }
        return label
    }

    private var punchSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(RewardsMessages.punchCardsTitle)
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(presentation.punchCards.enumerated()), id: \.offset) { _, card in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Image(systemName: card.done ? "checkmark.circle" : "circle.dashed")
                        .foregroundStyle(card.done ? Color.success : Color.inkMuted)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        punchText(card)
                            .font(Typography.rowDetail)
                        if !card.locked.isEmpty {
                            Text(card.locked)
                                .font(Typography.rowDetail)
                                .foregroundStyle(.inkSoft)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(punchLabel(card))
                .accessibilityIdentifier("\(identifier).punch")
            }
        }
    }

    private func punchText(_ card: PunchCardLine) -> Text {
        var text = AttributedString()
        text.append(card.title, color: .ink, weight: .medium)
        if !card.progress.isEmpty { text.append(" · \(card.progress)", color: .inkSoft) }
        if !card.remaining.isEmpty { text.append(" · \(card.remaining)", color: .inkSoft) }
        return Text(text)
    }

    private func punchLabel(_ card: PunchCardLine) -> String {
        var parts = [card.title]
        if !card.progress.isEmpty { parts.append(card.progress) }
        if !card.remaining.isEmpty { parts.append(card.remaining) }
        if !card.locked.isEmpty { parts.append(card.locked) }
        return (card.done ? RewardsMessages.punchCardDone : RewardsMessages.punchCardActive) + "："
            + parts.joined(separator: "，")
    }
}
