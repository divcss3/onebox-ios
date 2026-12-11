import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 会话列表对齐 Web 的 `AgentView.vue` 与 `ThreadList.vue`：10 秒刷新第一页、往下翻出来的更早的会话刷新时不丢；
/// 已经有内容在显示，读失败就沿用、不说，失败只在第一次加载时说；删除同一时刻只删一个。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentThreadListModelTests {
    private let threadA = makeThread(id: "a", title: "甲")
    private let threadB = makeThread(id: "b", title: "乙")
    private let threadC = makeThread(id: "c", title: "丙")
    private let threadD = makeThread(id: "d", title: "丁")
    private let toasts = ToastCenter()

    private func make(_ api: ScriptedAgentAPI, clock: ManualClock = ManualClock()) -> AgentThreadListModel {
        AgentThreadListModel(api: api, toasts: toasts, clock: clock)
    }

    private func ids(_ model: AgentThreadListModel) -> [String] { model.threads.map(\.id) }

    // MARK: 读

    @Test("读到之前是「加载中」：没有会话，也没有更早的")
    func nothingBeforeTheFirstRead() {
        let model = make(ScriptedAgentAPI())
        #expect(model.state == .loading)
        #expect(model.threads.isEmpty)
        #expect(!model.hasMore)
        #expect(model.actionFailure == nil)
        #expect(AgentThreadListModel.interval == .seconds(10))
    }

    @Test("读到了：第一页的会话按服务器给的顺序，游标非空就还有更早的")
    func loadsTheFirstPage() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB], next: "cursor-1")) }
        let model = make(api)
        await model.load()
        #expect(model.state == .ready)
        #expect(ids(model) == ["a", "b"])
        #expect(model.hasMore)
        #expect(api.threadCalls == [nil])
    }

    @Test("游标是空串：没有更早的了；列表为空是「加载好了、没有会话」，不是加载中")
    func lastPageAndEmptyList() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([])) }
        let model = make(api)
        await model.load()
        #expect(model.state == .ready)
        #expect(model.threads.isEmpty)
        #expect(!model.hasMore)
    }

    @Test("第一次就读失败：写服务器的原话；重试时先回到加载中，读到之后恢复")
    func firstFailureThenRetry() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .failure(makeApiError(500, "读取会话列表失败")) }
        let model = make(api)
        await model.load()
        #expect(model.state == .failed("读取会话列表失败"))

        api.threadsHold.isOn = true
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        let retrying = Task { await model.retry() }
        #expect(await eventually { model.state == .loading })
        api.threadsHold.release()
        await retrying.value
        #expect(model.state == .ready)
        #expect(ids(model) == ["a"])
    }

    @Test("读失败而不是服务器的话（不是 ApiError）：用兜底文案，不把内部细节讲给用户")
    func unknownErrorsUseTheFallback() async {
        struct Boom: Error {}
        let model = AgentThreadListModel(api: ThrowingThreadsAPI(error: Boom()), toasts: toasts, clock: ManualClock())
        await model.load()
        #expect(model.state == .failed(Messages.fallbackFailure))
    }

    @Test("已经有内容在显示：读失败就沿用，不说也不变")
    func aLaterFailureKeepsWhatIsShown() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        let model = make(api)
        await model.load()

        api.threadsAnswer = { _ in .failure(makeApiError(500, "读取会话列表失败")) }
        await model.load()
        #expect(model.state == .ready)
        #expect(ids(model) == ["a"])
    }

    @Test("取消（离开页面）不是失败：第一次加载被取消也不显示失败")
    func cancellationIsNotAFailure() async {
        let api = ScriptedAgentAPI()
        api.throwsCancellation = true
        let model = make(api)
        await model.load()
        #expect(model.state == .loading)
    }

    @Test("迟到的旧答案不会盖掉新的：先发的读取慢，后发的先回来，最后以后发的为准")
    func aLateOldAnswerIsDropped() async {
        let api = ScriptedAgentAPI()
        api.firstThreadsHold.isOn = true
        var answers = [threadPage([threadA]), threadPage([threadB])]
        api.threadsAnswer = { _ in .success(answers.removeFirst()) }
        let model = make(api)

        let slow = Task { await model.load() }
        #expect(await eventually { api.firstThreadsHold.count == 1 })
        await model.load()
        #expect(ids(model) == ["b"])

        api.firstThreadsHold.release()
        await slow.value
        #expect(ids(model) == ["b"])
    }

    // MARK: 往下翻

    @Test("翻页：把游标原样交给服务器，更早的接在后面，没有更早的了就收起按钮")
    func loadsMore() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA, self.threadB], next: "cursor-1"))
                : .success(threadPage([self.threadC, self.threadD]))
        }
        let model = make(api)
        await model.load()
        await model.loadMore()
        #expect(api.threadCalls == [nil, "cursor-1"])
        #expect(ids(model) == ["a", "b", "c", "d"])
        #expect(!model.hasMore)
        #expect(!model.loadingMore)
        #expect(model.moreError.isEmpty)

        await model.loadMore()
        #expect(api.threadCalls.count == 2)
    }

    @Test("翻页失败：原话写在按钮旁边，已有的会话不动，按钮还在；再翻成功后提示消失")
    func loadMoreFailureIsKeptNearTheButton() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA], next: "cursor-1")) : .failure(makeApiError(500, "读取更早的会话失败"))
        }
        let model = make(api)
        await model.load()
        await model.loadMore()
        #expect(model.moreError == "读取更早的会话失败")
        #expect(ids(model) == ["a"])
        #expect(model.hasMore)

        api.threadsAnswer = { _ in .success(threadPage([self.threadB])) }
        await model.loadMore()
        #expect(model.moreError.isEmpty)
        #expect(ids(model) == ["a", "b"])
    }

    @Test("同一刻只翻一页：翻页在路上时再点不会多发请求")
    func loadMoreIsSingleFlight() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA], next: "cursor-1")) : .success(threadPage([self.threadB]))
        }
        let model = make(api)
        await model.load()

        api.threadsHold.isOn = true
        let first = Task { await model.loadMore() }
        #expect(await eventually { model.loadingMore })
        await model.loadMore()
        #expect(api.threadCalls == [nil, "cursor-1"])

        api.threadsHold.release()
        await first.value
        #expect(ids(model) == ["a", "b"])
    }

    @Test("刷新第一页时翻出来的更早的会话不丢；两页里重复的只显示一次；有没有更早的以翻到的最后一页为准")
    func refreshKeepsOlderPages() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA, self.threadB], next: "cursor-1"))
                : .success(threadPage([self.threadB, self.threadC]))
        }
        let model = make(api)
        await model.load()
        await model.loadMore()
        #expect(ids(model) == ["a", "b", "c"])
        #expect(!model.hasMore)

        // 第一页换了新内容、游标也变了：翻出来的页留着，没有更早的这件事也不被新游标盖掉。
        api.threadsAnswer = { _ in .success(threadPage([self.threadD, self.threadA], next: "cursor-2")) }
        await model.load()
        #expect(ids(model) == ["d", "a", "b", "c"])
        #expect(!model.hasMore)
    }

    @Test("没翻过页时，刷新后有没有更早的以新的第一页为准")
    func refreshUpdatesTheCursorWhenNeverPaged() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA], next: "cursor-1")) }
        let model = make(api)
        await model.load()
        #expect(model.hasMore)
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        await model.load()
        #expect(!model.hasMore)
    }

    // MARK: 本地的增删改

    @Test("insert 把新会话放在最前面，已经在列表里的同一个会话不重复")
    func insertsAtTheTop() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()
        model.insert(threadC)
        #expect(ids(model) == ["c", "a", "b"])
        model.insert(threadB)
        #expect(ids(model) == ["b", "c", "a"])
    }

    @Test("retitle 改第一页与翻出来的页里的同一个会话；forget 两处都去掉")
    func retitleAndForget() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA], next: "cursor-1")) : .success(threadPage([self.threadB]))
        }
        let model = make(api)
        await model.load()
        await model.loadMore()

        model.retitle("a", to: "甲（新）")
        model.retitle("b", to: "乙（新）")
        #expect(model.threads.map(\.title) == ["甲（新）", "乙（新）"])

        model.forget("a")
        model.forget("b")
        #expect(model.threads.isEmpty)
    }

    @Test("读到、翻页、插入、改名、去掉之后都会通知页面重新判断服务商")
    func announcesChanges() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA], next: "cursor-1")) : .success(threadPage([self.threadB]))
        }
        let model = make(api)
        var changes = 0
        model.onChange = { changes += 1 }
        await model.load()
        #expect(changes == 1)
        await model.loadMore()
        #expect(changes == 2)
        model.insert(threadC)
        model.retitle("a", to: "x")
        model.forget("c")
        #expect(changes == 5)
    }

    // MARK: 删除

    @Test("删除成功：会话从列表里去掉，弹一条「已删除」，请求里是这个会话的编号")
    func removes() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()

        let removed = await model.remove("a")
        #expect(removed)
        #expect(api.writes == [.remove(id: "a")])
        #expect(ids(model) == ["b"])
        #expect(model.removingID == nil)
        #expect(model.actionFailure == nil)
        #expect(toasts.toasts.map(\.message) == ["已删除"])
    }

    @Test("删除失败：服务器的原话留在列表上面，会话原地留着，不弹提示（弹层会挡住它）")
    func removeFailure() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        api.removeAnswer = { _ in .failure(makeApiError(503, "没连上 Codex 服务")) }
        let model = make(api)
        await model.load()

        let removed = await model.remove("a")
        #expect(!removed)
        #expect(model.actionFailure == "没连上 Codex 服务")
        #expect(ids(model) == ["a"])
        #expect(model.removingID == nil)
        #expect(toasts.toasts.isEmpty)

        api.removeAnswer = { _ in .success(()) }
        #expect(await model.remove("a"))
        #expect(model.actionFailure == nil)
    }

    @Test("同一刻只删一个：删除在路上时再点删别的，不发请求、不改任何东西")
    func removeIsSingleFlight() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()

        api.writeHold.isOn = true
        let first = Task { await model.remove("a") }
        #expect(await eventually { model.removingID == "a" })
        #expect(await model.remove("b") == false)
        #expect(api.writes == [.remove(id: "a")])

        api.writeHold.release()
        #expect(await first.value)
        #expect(ids(model) == ["b"])
    }

    @Test("空编号不发请求")
    func removeRefusesAnEmptyID() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        #expect(await model.remove("") == false)
        #expect(api.writes.isEmpty)
    }

    @Test("删掉之后再读到的列表里还有它（删除前发出的读取晚到、读写有延迟）：不让它冒回来")
    func aRemovedThreadDoesNotComeBack() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()
        #expect(await model.remove("a"))

        await model.load()
        #expect(ids(model) == ["b"], "服务器的列表里仍有它，也不再显示")
    }

    @Test("删除时恰好有一次读取在路上：它带着删除前的列表晚到，不能把会话带回来")
    func aReadInFlightDuringRemovalDoesNotBringItBack() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()

        api.threadsHold.isOn = true
        let slow = Task { await model.load() }
        #expect(await eventually { api.threadsHold.count == 1 })
        api.threadsHold.isOn = false
        #expect(await model.remove("a"))
        #expect(ids(model) == ["b"])

        api.threadsHold.release()
        await slow.value
        #expect(ids(model) == ["b"])
    }

    @Test("翻出来的更早的会话里有删掉过的：同样不显示")
    func olderPagesSkipRemovedThreads() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA, self.threadB], next: "c1"))
                : .success(threadPage([self.threadC, self.threadD]))
        }
        let model = make(api)
        await model.load()
        #expect(await model.remove("c"))

        await model.loadMore()
        #expect(ids(model) == ["a", "b", "d"])
    }

    @Test("改名之后再读到的列表里还是旧名字（改名前发出的读取晚到、读写有延迟）：先沿用新名字")
    func aRenamedThreadKeepsItsNewNameOverAStaleRead() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()
        model.retitle("a", to: "甲（新）")

        await model.load()
        #expect(model.threads.map(\.title) == ["甲（新）", "乙"])
    }

    @Test("改名时恰好有一次读取在路上：它带着旧名字晚到，不能把名字改回去")
    func aReadInFlightDuringARenameDoesNotRevertIt() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()

        api.threadsHold.isOn = true
        let slow = Task { await model.load() }
        #expect(await eventually { api.threadsHold.count == 1 })
        api.threadsHold.isOn = false
        model.retitle("a", to: "甲（新）")

        api.threadsHold.release()
        await slow.value
        #expect(model.threads.map(\.title) == ["甲（新）", "乙"])
    }

    @Test("读到的名字已经是新名字：改名认账，不再叠；别处之后又改的名字照常显示")
    func aRenameIsSettledOnceTheListAgrees() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()
        model.retitle("a", to: "甲（新）")

        var agreed = threadA
        agreed.title = "甲（新）"
        api.threadsAnswer = { _ in .success(threadPage([agreed, self.threadB])) }
        await model.load()
        #expect(model.threads.map(\.title) == ["甲（新）", "乙"])

        var elsewhere = threadA
        elsewhere.title = "别处又改的"
        api.threadsAnswer = { _ in .success(threadPage([elsewhere, self.threadB])) }
        await model.load()
        #expect(model.threads.map(\.title) == ["别处又改的", "乙"])
    }

    @Test("容忍旧名字的次数有限：再多读到几次旧名字就以服务器为准，不会一直压着")
    func aRenameOnlyOutlastsAFewStaleReads() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA, self.threadB])) }
        let model = make(api)
        await model.load()
        model.retitle("a", to: "甲（新）")

        for _ in 0..<AgentThreadListModel.staleReadsAllowed {
            await model.load()
            #expect(model.threads.map(\.title) == ["甲（新）", "乙"])
        }
        await model.load()
        #expect(model.threads.map(\.title) == ["甲", "乙"])
    }

    @Test("再改一次名：重新算容忍的次数，叠的是最后一个名字")
    func renamingAgainStartsOver() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        let model = make(api)
        await model.load()
        model.retitle("a", to: "甲（一）")
        await model.load()
        #expect(model.threads.map(\.title) == ["甲（一）"])

        model.retitle("a", to: "甲（二）")
        for _ in 0..<AgentThreadListModel.staleReadsAllowed {
            await model.load()
            #expect(model.threads.map(\.title) == ["甲（二）"])
        }
        await model.load()
        #expect(model.threads.map(\.title) == ["甲"], "次数是重新算的，用完了以服务器为准")
    }

    @Test("翻出来的更早的页里的会话改了名：刷新第一页不会改回去")
    func aRenameOnAnOlderPageSurvivesARefresh() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { before in
            before == nil
                ? .success(threadPage([self.threadA], next: "c1")) : .success(threadPage([self.threadB]))
        }
        let model = make(api)
        await model.load()
        await model.loadMore()
        model.retitle("b", to: "乙（新）")

        await model.load()
        #expect(model.threads.map(\.title) == ["甲", "乙（新）"])
    }

    @Test("删除时被取消（离开页面）：不算失败，不提示，会话还在")
    func removeCancellation() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        let model = make(api)
        await model.load()
        api.throwsCancellation = true
        #expect(await model.remove("a") == false)
        #expect(model.actionFailure == nil)
        #expect(ids(model) == ["a"])
        #expect(toasts.toasts.isEmpty)
    }

    @Test("删除时被门禁挡下（请先登录）：认证流程会接手，这里不说话")
    func removeGateRefusal() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        api.removeAnswer = { _ in .failure(makeApiError(401, Messages.gateRefused)) }
        let model = make(api)
        await model.load()
        #expect(await model.remove("a") == false)
        #expect(model.actionFailure == nil)
        #expect(toasts.toasts.isEmpty)
    }

    @Test("dismissFailure 清掉失败的提示")
    func dismissesTheFailure() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([self.threadA])) }
        api.removeAnswer = { _ in .failure(makeApiError(503, "没连上 Codex 服务")) }
        let model = make(api)
        await model.load()
        _ = await model.remove("a")
        model.dismissFailure()
        #expect(model.actionFailure == nil)
    }

    // MARK: 轮询

    @Test("每 10 秒刷新一次：开始就读，差一秒不读，到点再读")
    func refreshesEveryTenSeconds() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.threadCalls.count == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(9))
        #expect(api.threadCalls.count == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.threadCalls.count == 2 })
        model.stop()
    }

    @Test("进后台就歇着，回前台立刻补读一次；refresh 并入在路上的那次")
    func pauseResumeAndRefresh() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.threadCalls.count == 1 })
        #expect(await clock.waitForSleepers(1))

        model.pause()
        await clock.advance(by: .seconds(60))
        #expect(api.threadCalls.count == 1)
        model.resume()
        #expect(await eventually { api.threadCalls.count == 2 })

        await model.refresh()
        #expect(api.threadCalls.count == 3)
        model.stop()
    }

    @Test("还没开始轮询时 refresh 也能读一次")
    func refreshWithoutPolling() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.refresh()
        #expect(api.threadCalls.count == 1)
        #expect(model.state == .ready)
    }
}
