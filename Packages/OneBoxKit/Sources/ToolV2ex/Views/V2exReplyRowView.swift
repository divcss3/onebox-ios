import OneBoxDesign
import SwiftUI

/// V2exReplyRowView 是主题详情里的一条回复：头像、作者、楼主徽标、时间、感谢数、楼层与 Markdown 正文；
/// 嵌套回复由外面按深度缩进，超过 4 层不再继续加深。
struct V2exReplyRowView: View {
    let row: V2exReplyRow
    let topicAuthor: String

    private var reply: TopicReply { row.reply }
    private var authorLabel: String { reply.author.isEmpty ? V2exMessages.unknownUser : reply.author }
    private var isOP: Bool { !reply.author.isEmpty && reply.author == topicAuthor }

    var body: some View {
        OneBoxCard {
            HStack(alignment: .top, spacing: Spacing.md) {
                V2exAvatarView(src: reply.avatarURL, name: authorLabel)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(authorLabel)
                            .font(Typography.cardTitle)
                            .foregroundStyle(.ink)
                        if isOP {
                            Chip(V2exMessages.opBadge, tone: .accent)
                                .accessibilityIdentifier("v2ex.reply.op.\(reply.id)")
                        }
                        Spacer(minLength: Spacing.sm)
                        Text(verbatim: V2exMessages.floorMark(reply.floor))
                            .font(Typography.caption.monospacedDigit())
                            .foregroundStyle(.inkSoft)
                            .accessibilityLabel(V2exMessages.floorMark(reply.floor))
                    }
                    WrapLayout(spacing: Spacing.sm, lineSpacing: Spacing.xs) {
                        if reply.created > 0 {
                            V2exTimeText(unixSeconds: reply.created)
                        }
                        if reply.thanks > 0 {
                            V2exThanksLabel(thanks: reply.thanks, replyID: reply.id)
                        }
                    }
                    if !reply.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        V2exMarkdownView(reply.content)
                    }
                }
            }
        }
        .padding(.leading, CGFloat(min(row.depth, 4)) * Spacing.md)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.reply.\(reply.id)")
        .accessibilityValue(V2exMessages.replyDepthValue(row.depth + 1))
    }
}
