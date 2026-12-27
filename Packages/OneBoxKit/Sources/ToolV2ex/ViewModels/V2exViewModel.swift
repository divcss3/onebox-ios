import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// V2exFeedState 是已经读到的一页列表：当前页、还有没有下一页与主题。
public struct V2exFeedState: Sendable, Equatable {
    public var items: [TopicSummary]
    public var page: Int
    public var hasMore: Bool

    public init(items: [TopicSummary] = [], page: Int = 1, hasMore: Bool = false) {
        self.items = items
        self.page = page
        self.hasMore = hasMore
    }
}

/// V2exViewModel 管列表页的标签、刷新、翻页与加载状态，行为逐条对齐 Web 的 `V2exView.vue`。
@MainActor @Observable
public final class V2exViewModel {
    public private(set) var tabs: [V2exTab] = V2exTab.defaultTabs
    public private(set) var homeOptions: [V2exTab] = []
    public private(set) var selectedTabID: String = V2exTab.defaultTabs[0].tabID
    public private(set) var feedState: LoadState<V2exFeedState> = .loading
    public private(set) var refreshFailed = false
    public private(set) var loadingMore = false
    public private(set) var moreError = ""
    public private(set) var isRefreshing = false

    let context: ToolContext
    let api: any V2exAPI
    @ObservationIgnored private var started = false
    @ObservationIgnored private var generation = 0

    public init(context: ToolContext, api: (any V2exAPI)? = nil) {
        self.context = context
        self.api = api ?? LiveV2exAPI(client: context.api)
    }

    /// selectedTab 是此刻选中的标签；选中的标签被删掉之后退回第一个。
    public var selectedTab: V2exTab? {
        tabs.first { $0.tabID == selectedTabID } ?? tabs.first
    }

    /// isLoading 给导航栏的刷新按钮用：初次读取、换标签与下拉刷新时都转圈。
    public var isLoading: Bool { feedState.isLoading || isRefreshing }

    public var items: [TopicSummary] { feedState.value?.items ?? [] }
    public var hasMore: Bool { feedState.value?.hasMore ?? false }

    /// start 进入页面时只读一次：先读自定义标签，再读当前标签的列表。已经在跑或跑过就什么也不做。
    public func start() async {
        guard !started else { return }
        started = true
        await loadTabs()
        await loadFeed(refreshQuery: false, resetState: true)
    }

    private func loadTabs() async {
        do {
            let result = try await api.tabs()
            if !result.tabs.isEmpty { tabs = result.tabs }
            homeOptions = result.homeOptions
            if !tabs.contains(where: { $0.tabID == selectedTabID }), let first = tabs.first {
                selectedTabID = first.tabID
            }
        } catch is CancellationError {
            return
        } catch {
            // 读不到自定义标签时继续用默认的最热 / 问与答，不影响浏览。
        }
    }

    /// select 切换标签：清除上一标签的列表并从头读。选中同一个标签不做任何事。
    public func select(_ tab: V2exTab) async {
        guard tab.tabID != selectedTabID else { return }
        selectedTabID = tab.tabID
        await loadFeed(refreshQuery: false, resetState: true)
    }

    /// refresh 是「刷新」与下拉刷新：带 `refresh=1` 绕过服务端缓存；已有内容时失败只留旧内容并标明过期。
    public func refresh() async {
        await loadFeed(refreshQuery: true, resetState: false)
    }

    /// retry 是第一次失败后的「重试」：先回到加载中，再带 `refresh=1` 重读。
    public func retry() async {
        feedState.restart()
        await loadFeed(refreshQuery: true, resetState: false)
    }

    private func loadFeed(refreshQuery: Bool, resetState: Bool) async {
        guard let requested = selectedTab else { return }
        generation += 1
        let mine = generation
        let requestedID = requested.tabID
        if resetState {
            feedState = .loading
            isRefreshing = false
        } else {
            feedState.restart()
            isRefreshing = feedState.value != nil
        }
        refreshFailed = false
        loadingMore = false
        moreError = ""
        await Task { await self.fetchFeed(generation: mine, tab: requested, refreshQuery: refreshQuery) }.value
        if mine == generation, selectedTabID != requestedID {
            // 标签在这轮请求里被换掉了；新的加载会自己维护状态。
            isRefreshing = false
        }
    }

    private func fetchFeed(generation mine: Int, tab: V2exTab, refreshQuery: Bool) async {
        let result: Result<FeedResponse, any Error>
        do {
            result = .success(try await api.feed(kind: tab.kind, target: tab.target, page: 1, refresh: refreshQuery))
        } catch is CancellationError {
            if mine == generation { isRefreshing = false }
            return
        } catch {
            result = .failure(error)
        }
        guard mine == generation, !Task.isCancelled else { return }
        isRefreshing = false
        switch result {
        case .success(let response):
            refreshFailed = feedState.finish(
                .success(V2exFeedState(items: response.items, page: response.page, hasMore: response.hasMore)))
        case .failure(let error):
            refreshFailed = feedState.finish(.failure(error))
        }
    }

    /// loadMore 往后翻一页并去重追加。失败只写在列表底部，留着已有内容可以再点；同一刻只翻一页。
    public func loadMore() async {
        guard let requested = selectedTab, !loadingMore, let current = feedState.value, current.hasMore else {
            return
        }
        let mine = generation
        let requestedID = requested.tabID
        let nextPage = current.page + 1
        loadingMore = true
        moreError = ""
        let result: Result<FeedResponse, any Error>
        do {
            result = .success(
                try await api.feed(kind: requested.kind, target: requested.target, page: nextPage, refresh: false))
        } catch is CancellationError {
            if mine == generation { loadingMore = false }
            return
        } catch {
            result = .failure(error)
        }
        guard mine == generation, selectedTab?.tabID == requestedID, !Task.isCancelled else { return }
        loadingMore = false
        switch result {
        case .success(let response):
            guard case .loaded(var state) = feedState else { return }
            let seen = Set(state.items.map(\.id))
            state.items.append(contentsOf: response.items.filter { !seen.contains($0.id) })
            state.page = response.page
            state.hasMore = response.hasMore
            feedState = .loaded(state)
            moreError = ""
        case .failure(let error):
            moreError = describeError(error)
        }
    }

    /// applySavedTabs 保存自定义标签之后整体替换；选中的标签不在了就退回第一个并重读列表。
    public func applySavedTabs(_ result: TabsResponse) async {
        let next = result.tabs.isEmpty ? V2exTab.defaultTabs : result.tabs
        tabs = next
        homeOptions = result.homeOptions
        if !next.contains(where: { $0.tabID == selectedTabID }), let first = next.first {
            selectedTabID = first.tabID
            await loadFeed(refreshQuery: false, resetState: true)
        }
    }

    /// makeTabsEditor 每次打开「管理标签」都造一份从当前标签开始的新草稿。
    public func makeTabsEditor() -> V2exTabsEditorModel {
        V2exTabsEditorModel(context: context, tabs: tabs, homeOptions: homeOptions)
    }
}
