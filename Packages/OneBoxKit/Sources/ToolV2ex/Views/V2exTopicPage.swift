import OneBoxCore
import OneBoxDesign
import SwiftUI

/// V2exTopicPage 是主题详情页：正文与树形回复都是从 `GET /api/v2ex/topics/:id` 读到的，点进一张主题卡片推入这里。
struct V2exTopicPage: View {
    let topicID: Int
    let context: ToolContext
    let checkin: V2exCheckinModel

    @State private var model: V2exTopicViewModel

    init(topicID: Int, context: ToolContext, checkin: V2exCheckinModel) {
        self.topicID = topicID
        self.context = context
        self.checkin = checkin
        _model = State(initialValue: V2exTopicViewModel(topicID: topicID, context: context))
    }

    var body: some View {
        PageScaffold {
            V2exCheckinView(model: checkin)
            content
        }
        .refreshable {
            await model.refresh()
            await checkin.load()
        }
        .navigationTitle(model.topic?.title ?? "")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PageAction(
                    V2exMessages.refresh, systemImage: "arrow.clockwise", isLoading: model.isLoading
                ) {
                    Task {
                        await model.refresh()
                        await checkin.load()
                    }
                }
                .accessibilityIdentifier("v2ex.topic.refresh")
            }
        }
        .task { await model.load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.topic.page")
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            V2exTopicPlaceholder()
        case .failed(let message):
            InlineAlert(title: V2exMessages.loadTopicFailed, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let topic):
            loaded(topic)
        }
    }

    private func loaded(_ topic: TopicDetail) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if model.refreshFailed {
                StaleNote()
            }
            header(topic)
            if !topic.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                OneBoxCard {
                    V2exMarkdownView(topic.content)
                }
                .accessibilityIdentifier("v2ex.topic.content")
            }
            replies(topic)
        }
    }

    private func header(_ topic: TopicDetail) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(topic.title)
                .font(Typography.title)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("v2ex.topic.title")
            HStack(alignment: .top, spacing: Spacing.md) {
                V2exAvatarView(
                    src: topic.avatarURL,
                    name: topic.author.isEmpty ? V2exMessages.unknownUser : topic.author,
                    size: .medium)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(topic.author.isEmpty ? V2exMessages.unknownUser : topic.author)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                    WrapLayout(spacing: Spacing.sm, lineSpacing: Spacing.xs) {
                        V2exNodeChip(name: topic.nodeName, title: topic.nodeTitle)
                        if topic.votes > 0 {
                            V2exVotesLabel(votes: topic.votes)
                        }
                        if topic.created > 0 {
                            V2exTimeText(unixSeconds: topic.created, suffix: V2exMessages.published)
                        }
                        Text(verbatim: "\(topic.repliesCount) \(V2exMessages.replyCountSuffix)")
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("v2ex.topic.header")
        }
    }

    private func replies(_ topic: TopicDetail) -> some View {
        let rows = V2exThreads.rows(topic.replies)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(V2exMessages.repliesTitle)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.sm)
                Text(verbatim: V2exMessages.repliesCountLine(rows.count))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("v2ex.replies.count")
            }
            .padding(.horizontal, Spacing.lg)
            if rows.isEmpty {
                OneBoxCard {
                    EmptyHint(V2exMessages.noReplies)
                }
                .accessibilityIdentifier("v2ex.replies.empty")
            } else {
                LazyVStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(rows, id: \.reply.id) { row in
                        V2exReplyRowView(row: row, topicAuthor: topic.author)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.replies")
    }
}

/// V2exTopicPlaceholder 是主题第一次读到之前的骨架：正文与回复各占一块，读屏只读第一块的「正在加载…」。
private struct V2exTopicPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            OneBoxCard { LoadingPlaceholder(rows: 4) }
            Group {
                OneBoxCard { LoadingPlaceholder(rows: 4) }
                OneBoxCard { LoadingPlaceholder(rows: 3) }
            }
            .accessibilityHidden(true)
        }
    }
}
