import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 「打点记录」弹层里云服务那份列表：每次读都领一个号（迟到的旧回答不能盖掉新的）、删一条不确认、清空只清到看见的最大编号。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MarksListModelTests {
    private func makeModel(_ api: FakeMarksAPI) -> MarksListModel {
        MarksListModel(api: api)
    }

    private func list(_ marks: [WeizhangMark]) -> Result<WeizhangMarkList, any Error> {
        .success(WeizhangMarkList(records: marks))
    }

    // MARK: 读

    @Test("读到了：列表就是服务器给的，时刻从新到旧的顺序不动")
    func loadsTheList() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12), sampleMark(11), sampleMark(10)])]
        let model = makeModel(api)
        #expect(model.state.isLoading)
        await model.load()
        #expect(model.marks.map(\.id) == [12, 11, 10])
        #expect(model.newestID == 12)
        #expect(!model.refreshing)
        #expect(!model.refreshFailed)
    }

    @Test("一直没读到过：整块显示失败与服务器的原话，点重试再读")
    func failureThenRetry() async {
        let api = FakeMarksAPI()
        api.listResults = [
            .failure(ApiError(status: 502, message: "连不上打点服务，请稍后再试")), list([sampleMark(1)]),
        ]
        let model = makeModel(api)
        await model.load()
        #expect(model.state.failureMessage == "连不上打点服务，请稍后再试")
        await model.retry()
        #expect(model.marks.map(\.id) == [1])
        #expect(model.state.failureMessage == nil)
    }

    @Test("已经有列表时刷新失败：旧列表照样可用，只提示刷新不了")
    func refreshFailureKeepsTheOldList() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(1)]), .failure(ApiError(status: 502, message: "连不上打点服务，请稍后再试"))]
        let model = makeModel(api)
        await model.load()
        await model.load()
        #expect(model.marks.map(\.id) == [1])
        #expect(model.refreshFailed)
        #expect(model.state.failureMessage == nil)
    }

    @Test("迟到的旧回答不能盖掉新的：先发的慢、后发的快，最后留下的是后发的")
    func staleAnswerIsIgnored() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(1)]), list([sampleMark(2)])]
        api.listHold.isOn = true
        let model = makeModel(api)
        let first = Task { await model.load() }
        #expect(await eventually { api.listHold.count == 1 })
        let second = Task { await model.load() }
        #expect(await eventually { api.listHold.count == 2 })
        // 后发的先回来，再放走先发的。
        api.listHold.releaseFirst()
        await first.value
        api.listHold.release()
        await second.value
        #expect(model.marks.map(\.id) == [2])
    }

    @Test("弹层关了：在路上的读取作废，回来也不改状态")
    func closeInvalidatesTheRead() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(1)])]
        api.listHold.isOn = true
        let model = makeModel(api)
        let reading = Task { await model.load() }
        #expect(await eventually { api.listHold.count == 1 })
        model.close()
        #expect(!model.refreshing)
        api.listHold.release()
        await reading.value
        #expect(model.state.isLoading)
    }

    // MARK: 删一条

    @Test("删一条：不需要确认，成功后从列表里去掉，别的不动")
    func removeDropsTheMark() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12), sampleMark(11)])]
        let model = makeModel(api)
        await model.load()
        await model.remove(sampleMark(12))
        #expect(api.calls.contains("remove 12"))
        #expect(model.marks.map(\.id) == [11])
        #expect(model.notice == nil)
        #expect(model.busyID == 0)
    }

    @Test("别处已经删掉了（404）：列表里不该再有它，用户要的结果已经有了，不提示")
    func removeOfAGoneMarkIsSilent() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12)])]
        api.removeError = ApiError(status: 404, message: "没有这条打点")
        let model = makeModel(api)
        await model.load()
        await model.remove(sampleMark(12))
        #expect(model.marks.isEmpty)
        #expect(model.notice == nil)
    }

    @Test("删除失败：服务器的原话写在弹层里，这一条还在")
    func removeFailureIsShownInTheSheet() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12)])]
        api.removeError = ApiError(status: 502, message: "连不上打点服务，请稍后再试")
        let model = makeModel(api)
        await model.load()
        await model.remove(sampleMark(12))
        #expect(model.marks.map(\.id) == [12])
        #expect(model.notice == MarksNotice(.error, "连不上打点服务，请稍后再试"))
    }

    // MARK: 清空

    @Test("清空只清到页面看见的最大编号，成功后重新读一遍，提示删掉了几条")
    func clearAllUpToTheNewestSeen() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12), sampleMark(11), sampleMark(10)]), list([sampleMark(13)])]
        api.clearResult = .success(3)
        let model = makeModel(api)
        await model.load()
        model.confirmingClear = true
        await model.clearAll()
        #expect(api.calls == ["marks", "clear 12", "marks"])
        // 清空期间新到的那一条，重新读之后在列表里。
        #expect(model.marks.map(\.id) == [13])
        #expect(model.notice == MarksNotice(.ok, "已清空 3 条"))
        #expect(!model.confirmingClear)
        #expect(!model.clearing)
    }

    @Test("清空失败：原话写在弹层里，确认态收起，列表不变也不重读")
    func clearFailure() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12)])]
        api.clearResult = .failure(ApiError(status: 502, message: "连不上打点服务，请稍后再试"))
        let model = makeModel(api)
        await model.load()
        model.confirmingClear = true
        await model.clearAll()
        #expect(api.calls == ["marks", "clear 12"])
        #expect(model.marks.map(\.id) == [12])
        #expect(model.notice == MarksNotice(.error, "连不上打点服务，请稍后再试"))
        #expect(!model.confirmingClear)
    }

    @Test("没有记录时没有「清空」")
    func emptyListCannotBeCleared() async {
        let api = FakeMarksAPI()
        api.listResults = [list([])]
        let model = makeModel(api)
        await model.load()
        #expect(!model.canClear)
        #expect(model.newestID == 0)
    }

    @Test("清空途中不能再删，也不能再点一次清空：同一刻只做一件事")
    func oneThingAtATime() async {
        let api = FakeMarksAPI()
        api.listResults = [list([sampleMark(12)]), list([])]
        let model = makeModel(api)
        await model.load()
        api.clearHold.isOn = true
        let clearing = Task { await model.clearAll() }
        #expect(await eventually { api.clearHold.count == 1 })
        #expect(model.clearing)
        await model.remove(sampleMark(12))
        await model.clearAll()
        #expect(api.calls.filter { $0.hasPrefix("remove") }.isEmpty)
        #expect(api.calls.filter { $0.hasPrefix("clear") }.count == 1)
        api.clearHold.release()
        await clearing.value
    }
}
