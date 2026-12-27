import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolV2ex

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exViewModelTests {
    private func make(_ api: ScriptedV2exAPI) -> V2exViewModel {
        V2exViewModel(context: v2exContext(), api: api)
    }

    @Test("进入页面：先读标签，再读第一个标签的第一页；重复 start 不重复请求")
    func startLoadsTabsThenFeed() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary()])
        }
        let vm = make(api)
        #expect(vm.tabs == V2exTab.defaultTabs)
        #expect(vm.feedState.isLoading)
        await vm.start()
        #expect(vm.tabs.map(\.tabID) == ["hot", "qna"])
        #expect(vm.homeOptions.count == 4)
        #expect(vm.selectedTabID == "hot")
        #expect(vm.items.map(\.id) == [101])
        #expect(api.tabsCalls == 1)
        #expect(api.feedCalls == [ScriptedV2exAPI.FeedCall(kind: .home, target: "hot", page: 1, refresh: false)])
        await vm.start()
        #expect(api.tabsCalls == 1)
        #expect(api.feedCalls.count == 1)
    }

    @Test("标签读失败：留着默认的最热与问与答，列表照常读")
    func tabsFailureKeepsDefaults() async {
        let api = ScriptedV2exAPI()
        api.tabsHandler = { throw v2exNetworkDown }
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 7)])
        }
        let vm = make(api)
        await vm.start()
        #expect(vm.tabs == V2exTab.defaultTabs)
        #expect(vm.homeOptions.isEmpty)
        #expect(vm.items.map(\.id) == [7])
        #expect(api.feedCalls.first?.target == "hot")
    }

    @Test("列表第一次读失败写服务器原话；点重试带 refresh=1 读到后恢复")
    func feedFailureThenRetry() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { _, _, _, _ in
            throw ApiError(status: 502, message: "读取 V2EX 列表失败，请稍后重试")
        }
        let vm = make(api)
        await vm.start()
        #expect(vm.feedState.failureMessage == "读取 V2EX 列表失败，请稍后重试")
        #expect(vm.items.isEmpty)

        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 9)])
        }
        await vm.retry()
        #expect(vm.items.map(\.id) == [9])
        #expect(vm.feedState.failureMessage == nil)
        #expect(api.feedCalls.last?.refresh == true)
    }

    @Test("已有列表时刷新失败：旧内容留着并标为过期，下次读到恢复")
    func refreshFailureKeepsOldContent() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 1)])
        }
        let vm = make(api)
        await vm.start()
        api.feedHandler = { _, _, _, _ in throw v2exNetworkDown }
        await vm.refresh()
        #expect(vm.items.map(\.id) == [1])
        #expect(vm.refreshFailed)
        #expect(vm.feedState.failureMessage == nil)
        #expect(api.feedCalls.last?.refresh == true)

        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 2)])
        }
        await vm.refresh()
        #expect(vm.items.map(\.id) == [2])
        #expect(!vm.refreshFailed)
    }

    @Test("空列表是读到空数组，不是失败")
    func emptyFeedIsLoaded() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [])
        }
        let vm = make(api)
        await vm.start()
        #expect(vm.feedState.value?.items.isEmpty == true)
        #expect(vm.feedState.failureMessage == nil)
        #expect(!vm.refreshFailed)
    }

    @Test("读取被取消不算失败：已有列表与失败标记都不动")
    func cancellationIsNotFailure() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 1)])
        }
        let vm = make(api)
        await vm.start()
        api.feedHandler = { _, _, _, _ in throw CancellationError() }
        await vm.refresh()
        #expect(vm.items.map(\.id) == [1])
        #expect(!vm.refreshFailed)
    }

    @Test("换标签后才回来的旧标签列表作废，不盖掉新标签的内容")
    func lateFeedFromPreviousTabIsDiscarded() async {
        let api = ScriptedV2exAPI()
        let hotHold = Hold()
        hotHold.isOn = true
        api.feedHandler = { kind, target, page, _ in
            if target == "hot" {
                await hotHold.wait()
                return sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 101)])
            }
            return sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 202)])
        }
        let vm = make(api)
        let starting = Task { await vm.start() }
        #expect(await eventually { api.feedCalls.count == 1 })
        let qna = V2exTab(kind: .home, target: "qna", title: "问与答")
        await vm.select(qna)
        #expect(vm.selectedTabID == "qna")
        #expect(vm.items.map(\.id) == [202])
        hotHold.release()
        await starting.value
        #expect(vm.selectedTabID == "qna")
        #expect(vm.items.map(\.id) == [202])
        #expect(api.feedCalls.map(\.target) == ["hot", "qna"])
    }

    @Test("选中同一个标签不重读")
    func selectingSameTabIsNoop() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 1)])
        }
        let vm = make(api)
        await vm.start()
        await vm.select(V2exTab(kind: .home, target: "hot", title: "最热"))
        #expect(api.feedCalls.count == 1)
    }

    @Test("节点标签加载更多：去重追加、更新页码与 has_more；失败只写原因，留着列表")
    func loadMoreAndFailure() async {
        let api = ScriptedV2exAPI()
        api.tabsHandler = { sampleTabsResponse(tabs: [sampleShareTab]) }
        let page1 = sampleFeedResponse(
            kind: .node, target: "share", page: 1, hasMore: true,
            items: [sampleTopicSummary(id: 1, title: "第一页一"), sampleTopicSummary(id: 2, title: "第一页二")])
        api.feedHandler = { _, _, _, _ in page1 }
        let vm = make(api)
        await vm.start()
        #expect(vm.items.map(\.id) == [1, 2])
        #expect(vm.hasMore)

        api.feedHandler = { _, _, _, _ in throw ApiError(status: 502, message: "读取 V2EX 列表失败，请稍后重试") }
        await vm.loadMore()
        #expect(vm.items.map(\.id) == [1, 2])
        #expect(vm.moreError == "读取 V2EX 列表失败，请稍后重试")
        #expect(vm.feedState.failureMessage == nil)
        #expect(!vm.loadingMore)

        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(
                kind: kind, target: target, page: page, hasMore: false,
                items: [sampleTopicSummary(id: 2, title: "重复的二"), sampleTopicSummary(id: 3, title: "第二页三")])
        }
        await vm.loadMore()
        #expect(vm.items.map(\.id) == [1, 2, 3])
        #expect(vm.items[1].title == "第一页二")
        #expect(vm.moreError.isEmpty)
        #expect(!vm.hasMore)
        #expect(api.feedCalls.last?.page == 2)
        #expect(api.feedCalls.last?.refresh == false)
        await vm.loadMore()
        #expect(api.feedCalls.count == 3, "没有下一页就不再请求")
    }

    @Test("翻页在途时换标签：迟到的下一页不追加到新标签列表里")
    func lateLoadMoreFromPreviousTabIsDiscarded() async {
        let api = ScriptedV2exAPI()
        api.tabsHandler = {
            sampleTabsResponse(tabs: [sampleShareTab, V2exTab(kind: .home, target: "qna", title: "问与答")])
        }
        let moreHold = Hold()
        api.feedHandler = { kind, target, page, _ in
            if target == "share", page == 2 {
                await moreHold.wait()
                return sampleFeedResponse(
                    kind: kind, target: target, page: page, hasMore: false,
                    items: [sampleTopicSummary(id: 999, title: "迟到的第二页")])
            }
            if target == "share" {
                return sampleFeedResponse(
                    kind: kind, target: target, page: 1, hasMore: true, items: [sampleTopicSummary(id: 1)])
            }
            return sampleFeedResponse(
                kind: kind, target: target, page: 1, hasMore: false, items: [sampleTopicSummary(id: 50)])
        }
        let vm = make(api)
        await vm.start()
        moreHold.isOn = true
        let loading = Task { await vm.loadMore() }
        #expect(await eventually { api.feedCalls.count == 2 })
        await vm.select(V2exTab(kind: .home, target: "qna", title: "问与答"))
        #expect(vm.items.map(\.id) == [50])
        moreHold.release()
        await loading.value
        #expect(vm.items.map(\.id) == [50])
        #expect(!vm.loadingMore)
    }

    @Test("保存标签后整体替换；选中的标签被删掉时退回第一个并重读，没删掉就不重读")
    func applySavedTabs() async {
        let api = ScriptedV2exAPI()
        api.feedHandler = { kind, target, page, _ in
            sampleFeedResponse(
                kind: kind, target: target, page: page, items: [sampleTopicSummary(id: 1, title: target)])
        }
        let vm = make(api)
        await vm.start()
        let qna = V2exTab(kind: .home, target: "qna", title: "问与答")
        let changed = TabsResponse(tabs: [qna], homeOptions: sampleHomeOptions())
        await vm.applySavedTabs(changed)
        #expect(vm.tabs == [qna])
        #expect(vm.selectedTabID == "qna")
        #expect(vm.items.first?.title == "qna")
        #expect(api.feedCalls.count == 2)

        let addBack = TabsResponse(
            tabs: [V2exTab(kind: .home, target: "hot", title: "最热"), qna], homeOptions: sampleHomeOptions())
        await vm.applySavedTabs(addBack)
        #expect(vm.selectedTabID == "qna")
        #expect(api.feedCalls.count == 2, "选中的标签还在，不重读列表")
        #expect(vm.tabs.count == 2)
    }
}
