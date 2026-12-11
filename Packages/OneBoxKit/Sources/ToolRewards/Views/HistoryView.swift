import OneBoxDesign
import SwiftUI

/// HistoryListView 是「运行记录」展开后的内容：一个分组，每一轮是其中的一行，新的在前。
struct HistoryListView: View {
    let runs: [HistoryRunRow]

    var body: some View {
        GroupedSection {
            ForEach(runs) { run in
                HistoryRunRowView(run: run)
            }
        }
    }
}

/// HistoryRunRowView 是一轮运行：开始时间与结果、共获得多少分与用时，下面是每个账号这一轮的结果。
struct HistoryRunRowView: View {
    let run: HistoryRunRow

    private var identifier: String { "rewards.history.run.\(run.id)" }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            header
            Text(run.summary)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("\(identifier).summary")
            if !run.accounts.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(run.accounts) { account in
                        accountRow(account)
                    }
                }
                .padding(.top, Spacing.sm)
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 先把内边距算进可点范围：无障碍元素的外框只包到子视图，不加它读到的行比实际的窄一圈。
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// header 把时间串与状态放一行；无障碍字号下放不下就竖排，别让时间串被拦腰折断。
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                time
                Spacer(minLength: Spacing.sm)
                StatusBadgeView(status: run.status)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                time
                StatusBadgeView(status: run.status)
            }
        }
    }

    private var time: some View {
        Text(run.started)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityIdentifier("\(identifier).time")
    }

    private func accountRow(_ account: HistoryAccountRow) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    email(account)
                    Spacer(minLength: Spacing.sm)
                    result(account)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    email(account)
                    result(account)
                }
            }
            if let note = account.note {
                Text(note.text)
                    .font(Typography.rowDetail)
                    .foregroundStyle(note.tone.textColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("\(identifier).account.\(account.id).note")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).account.\(account.id)")
    }

    private func email(_ account: HistoryAccountRow) -> some View {
        Text(account.email)
            .font(Typography.rowDetail)
            .foregroundStyle(.ink)
            .lineLimit(2)
            .truncationMode(.middle)
    }

    private func result(_ account: HistoryAccountRow) -> some View {
        HStack(spacing: Spacing.md) {
            Text(account.gain)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            StatusBadgeView(status: account.status)
        }
    }
}

/// ErrorLinesView 是「最近的错误」展开后的内容：一个分组，一条一行，上面是时间与名字，下面是脚本的原话。
struct ErrorLinesView: View {
    let entries: [LogEntry]

    var body: some View {
        GroupedSection {
            ForEach(Array(entries.enumerated()), id: \.offset) { offset, entry in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(RewardsHistory.errorHeader(entry))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                    Text(entry.message)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.ink)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("rewards.errors.line.\(offset)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.errors.list")
    }
}
