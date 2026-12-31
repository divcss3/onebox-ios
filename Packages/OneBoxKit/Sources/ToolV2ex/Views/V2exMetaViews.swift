import OneBoxDesign
import SwiftUI

/// V2exTimeText 显示相对时间，读屏与长按提示里带上精确的本地时间（Web 是悬停的 `title`）。
struct V2exTimeText: View {
    let unixSeconds: Int64
    var suffix: String?

    var body: some View {
        let relative = V2exFormat.relativeTime(unixSeconds)
        if !relative.isEmpty {
            let absolute = V2exFormat.absoluteTime(unixSeconds)
            let shown = suffix.map { "\(relative) \($0)" } ?? relative
            Text(verbatim: shown)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("\(shown)，\(absolute)")
                .help(absolute)
        }
    }
}

/// V2exVotesLabel 是主题赞同数：只有大于 0 才由调用方摆出来。
struct V2exVotesLabel: View {
    let votes: Int

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "chevron.up")
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(.inkSoft)
                .accessibilityHidden(true)
            Text(verbatim: "\(votes) \(V2exMessages.votes)")
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(votes) \(V2exMessages.votes)")
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// V2exThanksLabel 是回复的感谢数：红色实心爱心加数字，只读不展示点击。
struct V2exThanksLabel: View {
    let thanks: Int
    let replyID: Int

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "heart.fill")
                .font(Typography.caption)
                .foregroundStyle(Token.danger)
                .accessibilityHidden(true)
            Text(verbatim: "\(thanks)")
                .font(Typography.rowDetail)
                .foregroundStyle(Token.danger)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(thanks) \(V2exMessages.thanksSuffix)")
        .accessibilityIdentifier("v2ex.reply.thanks.\(replyID)")
    }
}

/// V2exNodeChip 是主题所属节点的小标签。
struct V2exNodeChip: View {
    let name: String
    let title: String

    var body: some View {
        let label = title.isEmpty ? name : title
        if !label.isEmpty {
            Text(label)
                .font(Typography.caption.weight(.medium))
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(Token.shade.opacity(0.06), in: .capsule)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
