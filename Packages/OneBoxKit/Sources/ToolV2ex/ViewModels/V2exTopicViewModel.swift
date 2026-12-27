import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// V2exTopicViewModel 管主题详情页的读取与刷新，行为对齐 Web 的 `TopicDetail.vue` 与 `V2exView.vue` 里主题那一段。
@MainActor @Observable
public final class V2exTopicViewModel {
    public private(set) var state: LoadState<TopicDetail> = .loading
    public private(set) var refreshFailed = false

    let topicID: Int
    let context: ToolContext
    let api: any V2exAPI
    @ObservationIgnored private var generation = 0

    public init(topicID: Int, context: ToolContext, api: (any V2exAPI)? = nil) {
        self.topicID = topicID
        self.context = context
        self.api = api ?? LiveV2exAPI(client: context.api)
    }

    public var topic: TopicDetail? { state.value }
    public var isLoading: Bool { state.isLoading }

    /// load 第一次读主题；`forceRefresh` 为真是重试、下拉刷新或刷新按钮，带 `refresh=1` 绕过缓存。
    public func load(forceRefresh: Bool = false) async {
        generation += 1
        let mine = generation
        state.restart()
        refreshFailed = false
        await Task { await self.fetch(generation: mine, forceRefresh: forceRefresh) }.value
    }

    private func fetch(generation mine: Int, forceRefresh: Bool) async {
        let result: Result<TopicDetail, any Error>
        do {
            result = .success(try await api.topic(id: topicID, refresh: forceRefresh))
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        guard mine == generation, !Task.isCancelled else { return }
        refreshFailed = state.finish(result)
    }

    /// refresh 是下拉刷新与导航栏的刷新；已有内容时失败只留旧内容并写明过期。
    public func refresh() async {
        await load(forceRefresh: true)
    }

    /// retry 是第一次失败后的重试，同样绕过缓存。
    public func retry() async {
        state.restart()
        await load(forceRefresh: true)
    }
}
