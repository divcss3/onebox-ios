import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

@MainActor
struct PresetsModelTests {
    private func makeModel(
        _ api: ScriptedWeizhangAPI, items: [WeizhangPreset] = [], toasts: ToastCenter = ToastCenter()
    ) -> PresetsModel {
        PresetsModel(items: items, api: api, toasts: toasts)
    }

    // MARK: 新增

    @Test("新增：去掉两端空白，成功后放在最前面并清空输入框")
    func addPutsTheNewOneFirst() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api, items: [samplePreset(1, "旧地址")])
        model.draft = "  新地址  "
        #expect(model.canAdd)
        await model.add()
        #expect(api.addedAddresses == ["新地址"])
        #expect(model.items.map(\.address) == ["新地址", "旧地址"])
        #expect(model.draft.isEmpty)
        #expect(model.failure == nil)
    }

    @Test("输入框是空的（或只有空白）：不能添加，也不发请求")
    func blankCannotBeAdded() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        #expect(!model.canAdd)
        model.draft = "   "
        #expect(!model.canAdd)
        await model.add()
        #expect(api.addedAddresses.isEmpty)
    }

    @Test("同样的地址已经有了：服务器的原话写在弹层里，输入框里的内容留着")
    func duplicateKeepsTheDraft() async {
        let api = ScriptedWeizhangAPI()
        api.addPresetResult = .failure(ApiError(status: 409, message: "已经有同样的预设地址了"))
        let toasts = ToastCenter()
        let model = makeModel(api, items: [samplePreset(1, "示例路")], toasts: toasts)
        model.draft = "示例路"
        await model.add()
        #expect(model.failure == "已经有同样的预设地址了")
        #expect(model.draft == "示例路")
        #expect(model.items.count == 1)
        #expect(toastMessages(toasts, .error).isEmpty)
    }

    @Test("添加途中再点添加：只发一个请求，期间不能再点")
    func doubleAddSendsOnce() async {
        let api = ScriptedWeizhangAPI()
        api.holdAddPreset = true
        let model = makeModel(api)
        model.draft = "新地址"
        let first = Task { await model.add() }
        #expect(await eventually { api.heldAddPresetCount == 1 })
        #expect(model.adding)
        #expect(!model.canAdd)
        await model.add()
        #expect(api.addedAddresses.count == 1)
        api.releaseAddPreset()
        await first.value
        #expect(!model.adding)
        #expect(model.items.count == 1)
    }

    // MARK: 修改

    @Test("修改：就地换掉那一条，其余不动，编辑态收起")
    func editReplacesInPlace() async throws {
        let api = ScriptedWeizhangAPI()
        let items = [samplePreset(2, "乙"), samplePreset(1, "甲")]
        let model = makeModel(api, items: items)
        model.startEdit(items[1])
        #expect(model.editingID == 1)
        #expect(model.editDraft == "甲")
        model.editDraft = "  甲改  "
        await model.saveEdit(items[1])
        #expect(api.updatedPresets == [WeizhangPreset(id: 1, address: "甲改")])
        #expect(model.items.map(\.address) == ["乙", "甲改"])
        #expect(model.editingID == 0)
    }

    @Test("改完和原来一样：不发请求，直接收起编辑态")
    func unchangedEditSendsNothing() async {
        let api = ScriptedWeizhangAPI()
        let items = [samplePreset(1, "甲")]
        let model = makeModel(api, items: items)
        model.startEdit(items[0])
        model.editDraft = " 甲 "
        await model.saveEdit(items[0])
        #expect(api.updatedPresets.isEmpty)
        #expect(model.editingID == 0)
    }

    @Test("改成空：不能存")
    func blankEditIsRefused() async {
        let api = ScriptedWeizhangAPI()
        let items = [samplePreset(1, "甲")]
        let model = makeModel(api, items: items)
        model.startEdit(items[0])
        model.editDraft = "   "
        await model.saveEdit(items[0])
        #expect(api.updatedPresets.isEmpty)
        #expect(model.editingID == 1)
    }

    @Test("改成已有的地址：409 的原话写在弹层里，仍在编辑态、内容留着")
    func editDuplicate() async {
        let api = ScriptedWeizhangAPI()
        api.updatePresetResult = .failure(ApiError(status: 409, message: "已经有同样的预设地址了"))
        let items = [samplePreset(1, "甲"), samplePreset(2, "乙")]
        let model = makeModel(api, items: items)
        model.startEdit(items[0])
        model.editDraft = "乙"
        await model.saveEdit(items[0])
        #expect(model.failure == "已经有同样的预设地址了")
        #expect(model.editingID == 1)
        #expect(model.editDraft == "乙")
        #expect(model.items.map(\.address) == ["甲", "乙"])
    }

    @Test("开始编辑别的一条：收起删除确认并清掉旧的失败原因")
    func startingAnEditResetsTheRest() async {
        let api = ScriptedWeizhangAPI()
        api.addPresetResult = .failure(networkDown)
        let items = [samplePreset(1, "甲"), samplePreset(2, "乙")]
        let model = makeModel(api, items: items)
        model.draft = "丙"
        await model.add()
        #expect(model.failure != nil)
        await model.remove(items[0])
        #expect(model.confirmingID == 1)
        model.startEdit(items[1])
        #expect(model.confirmingID == 0)
        #expect(model.failure == nil)
        #expect(model.editingID == 2)
    }

    // MARK: 删除

    @Test("删除要点两次：第一次只是进入确认，第二次才真的删")
    func removeNeedsTwoTaps() async {
        let api = ScriptedWeizhangAPI()
        let toasts = ToastCenter()
        let items = [samplePreset(1, "甲"), samplePreset(2, "乙")]
        let model = makeModel(api, items: items, toasts: toasts)
        await model.remove(items[0])
        #expect(model.confirmingID == 1)
        #expect(api.removedIDs.isEmpty)
        #expect(model.items.count == 2)

        await model.remove(items[0])
        #expect(api.removedIDs == [1])
        #expect(model.items.map(\.id) == [2])
        #expect(model.confirmingID == 0)
        #expect(toastMessages(toasts, .success) == ["已删除"])
    }

    @Test("确认到一半改点别的一条：确认移到那一条，前一条的确认作废")
    func confirmationMovesToTheOtherRow() async {
        let api = ScriptedWeizhangAPI()
        let items = [samplePreset(1, "甲"), samplePreset(2, "乙")]
        let model = makeModel(api, items: items)
        await model.remove(items[0])
        await model.remove(items[1])
        #expect(model.confirmingID == 2)
        #expect(api.removedIDs.isEmpty)
    }

    @Test("有一条正在删：别的行的点击不算数，也不会把确认挪走")
    func removalInFlightBlocksOthers() async {
        let api = ScriptedWeizhangAPI()
        api.holdRemovePreset = true
        let items = [samplePreset(1, "甲"), samplePreset(2, "乙")]
        let model = makeModel(api, items: items)
        await model.remove(items[0])
        let deleting = Task { await model.remove(items[0]) }
        #expect(await eventually { api.heldRemovePresetCount == 1 })
        #expect(model.busyID == 1)
        await model.remove(items[1])
        #expect(model.confirmingID == 1)
        #expect(api.removedIDs == [1])
        api.releaseRemovePreset()
        await deleting.value
        #expect(model.items.map(\.id) == [2])
    }

    @Test("取消确认：回到没有确认的状态，什么也没删")
    func cancelConfirm() async {
        let api = ScriptedWeizhangAPI()
        let items = [samplePreset(1, "甲")]
        let model = makeModel(api, items: items)
        await model.remove(items[0])
        model.cancelConfirm()
        #expect(model.confirmingID == 0)
        await model.remove(items[0])
        #expect(api.removedIDs.isEmpty, "取消之后再点，又是第一次")
    }

    @Test("删除失败：原因写在弹层里，这一条还在，仍然停在确认态方便重试")
    func removeFailure() async {
        let api = ScriptedWeizhangAPI()
        api.removePresetFailure = ApiError(status: 404, message: "接口不存在")
        let items = [samplePreset(1, "甲")]
        let model = makeModel(api, items: items)
        await model.remove(items[0])
        await model.remove(items[0])
        #expect(model.failure == "接口不存在")
        #expect(model.items.count == 1)
        #expect(model.confirmingID == 1)
        #expect(model.busyID == 0)
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，弹层里不写这句话")
    func gateRefusalIsNotShown() async {
        let api = ScriptedWeizhangAPI()
        api.addPresetResult = .failure(gateRefusal)
        let model = makeModel(api)
        model.draft = "新地址"
        await model.add()
        #expect(model.failure == nil)
    }

    @Test("页面读到新列表时整个换掉")
    func replaceSwapsTheList() {
        let model = makeModel(ScriptedWeizhangAPI(), items: [samplePreset(1)])
        model.replace(with: [samplePreset(5), samplePreset(4)])
        #expect(model.items.map(\.id) == [5, 4])
    }
}
