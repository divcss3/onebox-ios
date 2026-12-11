import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 「重命名会话」的规则对齐 Web 的 `RenameDialog.vue`：输入框从现在的名字开始，去掉首尾空白后不能是空的、也不能和现在的一样；
/// 最长 80 个字符；保存失败原话写在弹层里，输入的内容留着。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentRenameModelTests {
    private let toasts = ToastCenter()
    private let thread = makeThread(id: "fixture-thread-1", title: "排查磁盘占用")

    private func make(_ api: ScriptedAgentAPI, onRenamed: @escaping @MainActor (AgentThread) -> Void = { _ in })
        -> AgentRenameModel
    {
        AgentRenameModel(thread: thread, api: api, toasts: toasts, onRenamed: onRenamed)
    }

    @Test("输入框从现在的名字开始；名字最长 80 个字符")
    func startsFromTheCurrentName() {
        let model = make(ScriptedAgentAPI())
        #expect(model.draft == "排查磁盘占用")
        #expect(AgentRenameModel.maxLength == 80)
        #expect(!model.isSaving)
        #expect(model.failure == nil)
    }

    @Test("能不能保存：没改、改成空白、只多了空白都不行，真改了才行")
    func canSave() {
        let model = make(ScriptedAgentAPI())
        #expect(!model.canSave)
        model.draft = "   "
        #expect(!model.canSave)
        model.draft = ""
        #expect(!model.canSave)
        model.draft = "  排查磁盘占用  "
        #expect(!model.canSave)
        model.draft = "磁盘占用排查"
        #expect(model.canSave)
    }

    @Test("新名字是去掉首尾空白（含换行）的")
    func nextIsTrimmed() {
        let model = make(ScriptedAgentAPI())
        model.draft = "\n  新名字 \t"
        #expect(model.next == "新名字")
    }

    @Test("保存成功：请求里是去掉空白的新名字，弹「已重命名」，把服务器回的会话交给持有者")
    func saves() async {
        let api = ScriptedAgentAPI()
        var received: [AgentThread] = []
        let model = make(api) { received.append($0) }
        model.draft = "  磁盘占用排查（已改名） "

        let saved = await model.save()

        #expect(saved)
        #expect(api.writes == [.rename(id: "fixture-thread-1", title: "磁盘占用排查（已改名）")])
        #expect(received.map(\.title) == ["磁盘占用排查（已改名）"])
        #expect(toasts.toasts.map(\.message) == ["已重命名"])
        #expect(model.failure == nil)
        #expect(!model.isSaving)
    }

    @Test("不能保存时 save 什么也不做：不发请求")
    func savingWithoutChangesDoesNothing() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        #expect(await model.save() == false)
        model.draft = "   "
        #expect(await model.save() == false)
        #expect(api.writes.isEmpty)
    }

    @Test("保存失败：服务器的原话写在弹层里，输入的内容留着，不弹提示；改一改再存成功后失败消失")
    func failureStaysInTheSheet() async {
        let api = ScriptedAgentAPI()
        api.renameAnswer = { _, _ in .failure(makeApiError(503, "没连上 Codex 服务")) }
        let model = make(api)
        model.draft = "新名字"

        #expect(await model.save() == false)
        #expect(model.failure == "没连上 Codex 服务")
        #expect(model.draft == "新名字")
        #expect(toasts.toasts.isEmpty)
        #expect(model.canSave)

        api.renameAnswer = { id, title in .success(makeThread(id: id, title: title)) }
        #expect(await model.save())
        #expect(model.failure == nil)
    }

    @Test("同一刻只存一次：保存在路上时 canSave 为假，再点不会多发请求")
    func savingIsSingleFlight() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        model.draft = "新名字"

        api.writeHold.isOn = true
        let first = Task { await model.save() }
        #expect(await eventually { model.isSaving })
        #expect(!model.canSave)
        #expect(await model.save() == false)
        #expect(api.writes.count == 1)

        api.writeHold.release()
        #expect(await first.value)
        #expect(!model.isSaving)
    }

    @Test("保存时被取消（离开页面）：不算失败，不提示")
    func cancellation() async {
        let api = ScriptedAgentAPI()
        api.throwsCancellation = true
        let model = make(api)
        model.draft = "新名字"
        #expect(await model.save() == false)
        #expect(model.failure == nil)
        #expect(toasts.toasts.isEmpty)
        #expect(!model.isSaving)
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，这里不说话")
    func gateRefusal() async {
        let api = ScriptedAgentAPI()
        api.renameAnswer = { _, _ in .failure(makeApiError(401, Messages.gateRefused)) }
        let model = make(api)
        model.draft = "新名字"
        #expect(await model.save() == false)
        #expect(model.failure == nil)
    }

    @Test("不是 ApiError 的失败用兜底文案，不把内部细节讲给用户")
    func unknownErrorUsesTheFallback() async {
        struct Boom: Error {}
        let model = AgentRenameModel(
            thread: thread, api: ThrowingThreadsAPI(error: Boom()), toasts: toasts, onRenamed: { _ in })
        model.draft = "新名字"
        #expect(await model.save() == false)
        #expect(model.failure == Messages.fallbackFailure)
    }
}
