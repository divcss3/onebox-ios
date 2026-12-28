import OneBoxCore
import OneBoxDesign
import SwiftUI

/// V2exRoute 是从根页推入的二级页：主题详情。
private enum V2exRoute: Hashable {
    case topic(Int)
}

/// V2exPage 是列表页：标签栏固定在顶部，下面依次是签到状态与当前标签的主题列表；
/// 导航栏右侧是「管理标签」与刷新，点一张主题卡片推入主题详情。
struct V2exPage: View {
    let context: ToolContext
    @State private var model: V2exViewModel
    @State private var checkin: V2exCheckinModel
    @State private var editorSession: V2exTabsEditorSession?
    @Environment(\.v2exExternalImageOverrides) private var externalImages

    init(context: ToolContext) {
        self.context = context
        _model = State(initialValue: V2exViewModel(context: context))
        _checkin = State(initialValue: V2exCheckinModel(context: context))
    }

    var body: some View {
        VStack(spacing: 0) {
            V2exTabStrip(tabs: model.tabs, selectedID: model.selectedTab?.tabID ?? model.selectedTabID) { tab in
                Task { await model.select(tab) }
            }
            PageScaffold {
                V2exCheckinView(model: checkin)
                feedContent
            }
            .refreshable {
                await model.refresh()
                await checkin.load()
            }
        }
        .background(.canvas)
        .haptic(.selection, trigger: model.selectedTabID)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PageAction(V2exMessages.manageTabs, systemImage: "gearshape") {
                    editorSession = V2exTabsEditorSession(model: model.makeTabsEditor())
                }
                .accessibilityIdentifier("v2ex.manageTabs")
                PageAction(V2exMessages.refresh, systemImage: "arrow.clockwise", isLoading: model.isLoading) {
                    Task {
                        await model.refresh()
                        await checkin.load()
                    }
                }
                .accessibilityIdentifier("v2ex.refresh")
            }
        }
        .task { await model.start() }
        .task { await checkin.load() }
        .navigationDestination(for: V2exRoute.self) { route in
            switch route {
            case .topic(let id):
                // 推入的详情页挂在壳的 NavigationStack 上，根视图上的环境值传不进来，要在目的页再设一次。
                V2exTopicPage(topicID: id, context: context, checkin: checkin)
                    .environment(\.v2exExternalImageOverrides, externalImages)
            }
        }
        .sheet(item: $editorSession) { session in
            V2exTabsSheet(session: session) { result in
                await model.applySavedTabs(result)
            }
        }
    }

    @ViewBuilder private var feedContent: some View {
        switch model.feedState {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 4) }
        case .failed(let message):
            InlineAlert(title: V2exMessages.loadFeedFailed, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let state):
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if model.refreshFailed {
                    StaleNote()
                }
                if state.items.isEmpty {
                    EmptyState(systemImage: "text.bubble", title: V2exMessages.emptyFeed)
                } else {
                    feedList(state)
                }
            }
        }
    }

    private func feedList(_ state: V2exFeedState) -> some View {
        GroupedSection {
            ForEach(state.items) { item in
                NavigationLink(value: V2exRoute.topic(item.id)) {
                    V2exTopicRowView(item: item)
                }
                .buttonStyle(.groupedRow)
                .accessibilityLabel(V2exMessages.topicSummary(item))
                .accessibilityHint(V2exMessages.openTopicHint)
                .accessibilityIdentifier("v2ex.topic.\(item.id)")
            }
            if !model.moreError.isEmpty {
                Text(model.moreError)
                    .font(Typography.rowDetail)
                    .foregroundStyle(Token.danger)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.vertical, Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("v2ex.loadMore.error")
            }
            if state.hasMore || model.loadingMore || !model.moreError.isEmpty {
                GroupedButtonRow(
                    model.moreError.isEmpty ? V2exMessages.loadMore : V2exMessages.retryLoadMore,
                    systemImage: model.moreError.isEmpty ? "arrow.down.circle" : "arrow.clockwise",
                    isLoading: model.loadingMore
                ) {
                    Task { await model.loadMore() }
                }
                .accessibilityIdentifier("v2ex.loadMore")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.feed")
    }
}
