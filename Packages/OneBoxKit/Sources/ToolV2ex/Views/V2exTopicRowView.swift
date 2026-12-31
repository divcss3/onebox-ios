import OneBoxDesign
import SwiftUI

/// V2exTopicRowView 是列表里的一个主题：头像、标题、节点、作者、赞同数、相对时间与右上的回复数。
/// 节点与作者这一行不折行：折行会让各行高低不一，也把标题挤窄。
struct V2exTopicRowView: View {
    let item: TopicSummary

    private var nodeLabel: String { item.nodeTitle.isEmpty ? item.nodeName : item.nodeTitle }
    private var authorLabel: String { item.author.isEmpty ? V2exMessages.unknownUser : item.author }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            V2exAvatarView(src: item.avatarURL, name: authorLabel)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(item.title)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .center, spacing: Spacing.sm) {
                    if !nodeLabel.isEmpty {
                        V2exNodeChip(name: item.nodeName, title: item.nodeTitle)
                    }
                    Text(authorLabel)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .lineLimit(1)
                    if item.votes > 0 {
                        V2exVotesLabel(votes: item.votes)
                    }
                    if item.lastTouched > 0 {
                        V2exTimeText(unixSeconds: item.lastTouched)
                    }
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "\(item.replies)")
                .font(Typography.note.weight(.medium).monospacedDigit())
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(Token.shade.opacity(0.06), in: .capsule)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("\(item.replies) \(V2exMessages.replyCountSuffix)")
                .accessibilityIdentifier("v2ex.topic.replies.\(item.id)")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
