import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RecordListModelTests {
    private func makeModel(_ api: ScriptedRecordsAPI) -> RecordListModel {
        RecordListModel(api: api)
    }

    /// threePages 给「受理中」备好三页：前两页满了，第三页不满。
    private func scriptPending(_ api: ScriptedRecordsAPI) {
        api.answer(samplePage(page: 1, hasMore: true, items: [sampleRecord("1"), sampleRecord("2")]))
        api.answer(samplePage(page: 2, hasMore: true, items: [sampleRecord("3"), sampleRecord("4")]))
        api.answer(samplePage(page: 3, hasMore: false, items: [sampleRecord("5")]))
    }

    // MARK: 第一页

    @Test("资料没填齐：不去问上游，列表是空的")
    func notReadyAsksNothing() async {
        let api = ScriptedRecordsAPI()
        let model = makeModel(api)
        await model.restart(status: "0", ready: false)
        #expect(api.calls.isEmpty)
        #expect(!model.ready)
        #expect(model.items.isEmpty)
    }

    @Test("资料填齐：从第一页开始，带回条目、是否还有、三类计数，并告诉页面")
    func firstPage() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        var announced: [WeizhangRecordCounts] = []
        model.onCounts = { announced.append($0) }
        await model.restart(status: "0", ready: true)
        #expect(model.phase == .ready)
        #expect(model.items.map(\.id) == ["1", "2"])
        #expect(model.page == 1)
        #expect(model.hasMore)
        #expect(model.counts == sampleCounts())
        #expect(announced == [sampleCounts()])
        #expect(api.calls == ["0:1"])
    }

    @Test("「共 N 条」取正在看的那一类：受理中、审核通过、审核未通过各取自己的，不认识的状态没有")
    func totalFollowsTheStatus() async {
        let api = ScriptedRecordsAPI()
        api.answer(samplePage(status: "3", counts: sampleCounts(pending: 7, success: 8, failed: 9)))
        let model = makeModel(api)
        #expect(model.total == nil, "计数还没来")
        await model.restart(status: "3", ready: true)
        #expect(model.total == 8)

        api.answer(samplePage(status: "4", counts: sampleCounts(pending: 7, success: 8, failed: 9)))
        await model.restart(status: "4")
        #expect(model.total == 9)

        api.answer(samplePage(status: "0", counts: sampleCounts(pending: 7, success: 8, failed: 9)))
        await model.restart(status: "0")
        #expect(model.total == 7)

        api.answer(samplePage(status: "9", counts: sampleCounts()))
        await model.restart(status: "9")
        #expect(model.total == nil)
    }

    @Test("第一页失败：显示服务器的原话，重试之后恢复")
    func firstPageFailureThenRestart() async {
        let api = ScriptedRecordsAPI()
        api.fail(status: "0", page: 1, ApiError(status: 502, message: "上游暂时连不上"))
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        #expect(model.phase == .failed("上游暂时连不上"))
        #expect(model.items.isEmpty)

        scriptPending(api)
        await model.restart()
        #expect(model.phase == .ready)
        #expect(model.items.map(\.id) == ["1", "2"])
    }

    // MARK: 往下翻页

    @Test("滚到末尾取下一页：接在后面，直到上游说没有更多")
    func loadMoreAppends() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)

        await model.loadMore()
        #expect(model.items.map(\.id) == ["1", "2", "3", "4"])
        #expect(model.page == 2)
        #expect(model.hasMore)
        #expect(model.more == .idle)

        await model.loadMore()
        #expect(model.items.map(\.id) == ["1", "2", "3", "4", "5"])
        #expect(!model.hasMore)

        await model.loadMore()
        #expect(api.calls == ["0:1", "0:2", "0:3"], "没有更多了就不再问")
    }

    @Test("已经在取下一页时再触发：只发一个请求")
    func loadMoreIsNotReentrant() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        api.hold(status: "0", page: 2)

        async let first: Void = model.loadMore()
        #expect(await eventually { api.heldCount(status: "0", page: 2) == 1 })
        #expect(model.more == .loading)
        await model.loadMore()
        #expect(api.callCount(status: "0", page: 2) == 1)

        api.release(status: "0", page: 2)
        await first
        #expect(model.items.map(\.id) == ["1", "2", "3", "4"])
    }

    @Test("下一页失败：已有的条目留着，状态是失败；再点重试就取到了，不会自己再试")
    func loadMoreFailureThenRetry() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        api.fail(status: "0", page: 2, ApiError(status: 502, message: "上游暂时连不上"))
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)

        await model.loadMore()
        #expect(model.more == .failed("上游暂时连不上"))
        #expect(model.items.map(\.id) == ["1", "2"])
        #expect(model.page == 1, "没取到就还停在第一页")
        #expect(api.callCount(status: "0", page: 2) == 1)

        api.answer(samplePage(page: 2, hasMore: false, items: [sampleRecord("3")]))
        await model.loadMore()
        #expect(model.more == .idle)
        #expect(model.items.map(\.id) == ["1", "2", "3"])
    }

    @Test("记录会在页与页之间挪动：同一个编号只留第一次出现的那条，页内重复的也只留一条")
    func duplicatesAreDropped() async {
        let api = ScriptedRecordsAPI()
        api.answer(samplePage(page: 1, hasMore: true, items: [sampleRecord("1"), sampleRecord("2")]))
        api.answer(
            samplePage(
                page: 2, hasMore: false,
                items: [sampleRecord("2", carNum: "粤B22222"), sampleRecord("3"), sampleRecord("3", carNum: "粤B33333")]))
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        await model.loadMore()
        #expect(model.items.map(\.id) == ["1", "2", "3"])
        #expect(model.items[1].carNum == "粤B11111")
        #expect(model.items[2].carNum == "粤B11111")
    }

    @Test("第一页还没回来时，不会去取下一页")
    func loadMoreWaitsForTheFirstPage() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        api.hold(status: "0", page: 1)
        let model = makeModel(api)
        async let first: Void = model.restart(status: "0", ready: true)
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })
        await model.loadMore()
        #expect(api.callCount(status: "0", page: 2) == 0)
        api.release(status: "0", page: 1)
        await first
    }

    // MARK: 重新开始

    @Test("换标签：旧一轮迟到的回答不写进新的列表")
    func staleAnswerIsDropped() async {
        let api = ScriptedRecordsAPI()
        api.answer(samplePage(status: "0", items: [sampleRecord("1")]))
        api.answer(samplePage(status: "3", counts: sampleCounts(success: 5), items: [sampleRecord("9", status: "3")]))
        api.hold(status: "0", page: 1)
        let model = makeModel(api)
        var announced: [WeizhangRecordCounts] = []
        model.onCounts = { announced.append($0) }

        async let stale: Void = model.restart(status: "0", ready: true)
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })
        await model.restart(status: "3")
        #expect(model.items.map(\.id) == ["9"])

        api.release(status: "0", page: 1)
        await stale
        #expect(model.items.map(\.id) == ["9"], "迟到的『受理中』不能盖掉『审核通过』")
        #expect(model.status == "3")
        #expect(announced == [sampleCounts(success: 5)], "迟到的那一页也不上报计数")
    }

    @Test("重新开始之前在途的『下一页』：回来也不写进新的列表")
    func staleLoadMoreIsDropped() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        api.hold(status: "0", page: 2)
        async let stale: Void = model.loadMore()
        #expect(await eventually { api.heldCount(status: "0", page: 2) == 1 })

        await model.restart()
        #expect(model.items.map(\.id) == ["1", "2"])
        #expect(model.more == .idle)

        api.release(status: "0", page: 2)
        await stale
        #expect(model.items.map(\.id) == ["1", "2"])
        #expect(model.page == 1)
    }

    @Test("重新开始之前在途的『下一页』失败了：这个迟到的失败也不写进新的列表")
    func staleLoadMoreFailureIsDropped() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        api.fail(status: "0", page: 2)
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        api.hold(status: "0", page: 2)
        async let stale: Void = model.loadMore()
        #expect(await eventually { api.heldCount(status: "0", page: 2) == 1 })

        await model.restart()
        api.release(status: "0", page: 2)
        await stale
        #expect(model.more == .idle, "旧一轮的失败不能让新列表的末尾冒出「加载更多失败」")
        #expect(model.items.map(\.id) == ["1", "2"])
    }

    @Test("换标签之前在途的第一页失败了：这个迟到的失败也不能盖掉新标签的列表")
    func staleFirstPageFailureIsDropped() async {
        let api = ScriptedRecordsAPI()
        api.fail(status: "0", page: 1)
        api.answer(samplePage(status: "3", items: [sampleRecord("9", status: "3")]))
        api.hold(status: "0", page: 1)
        let model = makeModel(api)
        async let stale: Void = model.restart(status: "0", ready: true)
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })

        await model.restart(status: "3")
        api.release(status: "0", page: 1)
        await stale
        #expect(model.phase == .ready, "旧一轮的失败不能把新标签的列表换成失败态")
        #expect(model.items.map(\.id) == ["9"])
    }

    @Test("重新开始：清掉旧的条目与计数，再从第一页取")
    func restartClearsTheOldState() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        await model.restart(status: "0", ready: true)
        await model.loadMore()
        #expect(model.items.count == 4)

        api.hold(status: "0", page: 1)
        async let again: Void = model.restart()
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })
        #expect(model.items.isEmpty)
        #expect(model.counts == nil)
        #expect(model.page == 0)
        #expect(!model.hasMore)
        #expect(model.phase == .loading)
        api.release(status: "0", page: 1)
        await again
        #expect(model.items.map(\.id) == ["1", "2"])
    }

    @Test("资料补全：已经在看的标签随之从第一页取起")
    func readinessChangeRestarts() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        let model = makeModel(api)
        await model.restart(status: "0", ready: false)
        #expect(api.calls.isEmpty)
        await model.restart(ready: true)
        #expect(model.ready)
        #expect(model.items.map(\.id) == ["1", "2"])
    }

    @Test("任务被取消（离开页面、换了标签）：回来的结果一概丢掉")
    func cancelledTaskDropsTheAnswer() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        api.hold(status: "0", page: 1)
        let model = makeModel(api)
        let task = Task { await model.restart(status: "0", ready: true) }
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })
        task.cancel()
        api.release(status: "0", page: 1)
        await task.value
        #expect(model.items.isEmpty)
        #expect(model.counts == nil)
        #expect(model.phase == .loading, "被取消不是失败，不能让列表显示成「无法加载」")
    }

    @Test("cancel：作废在途的请求，之后到的回答不写进列表")
    func cancelInvalidatesInFlightRequests() async {
        let api = ScriptedRecordsAPI()
        scriptPending(api)
        api.hold(status: "0", page: 1)
        let model = makeModel(api)
        async let load: Void = model.restart(status: "0", ready: true)
        #expect(await eventually { api.heldCount(status: "0", page: 1) == 1 })
        model.cancel()
        api.release(status: "0", page: 1)
        await load
        #expect(model.items.isEmpty)
    }

    // MARK: 详情

    @Test("本地还留着举报的记录才有详情：打开、关闭；没有本地举报的打不开")
    func detailNeedsALocalReport() async {
        let api = ScriptedRecordsAPI()
        api.answer(
            samplePage(
                status: "3",
                items: [
                    sampleRecord("1", status: "3", local: detailReport(id: 5, status: .submitted)),
                    sampleRecord("2", status: "3"),
                ]))
        let model = makeModel(api)
        await model.restart(status: "3", ready: true)
        #expect(model.viewing == nil)
        model.showDetail(model.items[1])
        #expect(model.viewing == nil, "本地没有对应的举报，没有视频与截图可看")
        #expect(model.viewingID == nil, "也不能记着它：之后刷新读到了本地副本，详情不该自己冒出来")
        model.showDetail(model.items[0])
        #expect(model.viewing?.id == "1")
        #expect(model.viewing?.local?.id == 5)
        model.closeDetail()
        #expect(model.viewing == nil)
    }

    @Test("换标签、刷新（从第一页重新开始）：打开着的详情收起，同一条再出现也不会自己打开")
    func restartClosesTheDetail() async {
        let api = ScriptedRecordsAPI()
        api.answer(
            samplePage(
                status: "3", items: [sampleRecord("1", status: "3", local: detailReport(id: 5, status: .submitted))]))
        let model = makeModel(api)
        await model.restart(status: "3", ready: true)
        model.showDetail(model.items[0])
        #expect(model.viewing != nil)
        await model.restart()
        #expect(model.items.map(\.id) == ["1"], "同一条又读回来了")
        #expect(model.viewing == nil)
    }
}
