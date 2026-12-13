import OneBoxDesign
import SwiftUI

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
