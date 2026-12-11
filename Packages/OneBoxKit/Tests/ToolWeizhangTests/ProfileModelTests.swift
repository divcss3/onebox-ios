import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

@MainActor
struct ProfileModelTests {
    private func makeModel(
        _ api: ScriptedWeizhangAPI, toasts: ToastCenter = ToastCenter(),
        onSaved: @escaping @MainActor (WeizhangProfileView) -> Void = { _ in }
    ) -> ProfileModel {
        ProfileModel(api: api, toasts: toasts, onSaved: onSaved)
    }

    // MARK: 打开

    @Test("打开就取资料：每项一份草稿，起点是已保存的值，没改动时保存按钮不可用")
    func loadsDrafts() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        #expect(model.fields.count == 9)
        #expect(model.required.count == 7)
        #expect(model.optional.map(\.key) == ["query_id_card", "query_token"])
        #expect(model.drafts["name"] == "示例举报人")
        #expect(model.drafts["query_token"] == "")
        #expect(!model.canSave)
        #expect(model.change.isEmpty)
    }

    @Test("取资料失败：写下服务器的原话，重试之后恢复")
    func loadFailureThenRetry() async {
        let api = ScriptedWeizhangAPI()
        api.profileResult = .failure(networkDown)
        let model = makeModel(api)
        await model.load()
        #expect(model.state.failureMessage == networkDown.message)
        #expect(model.fields.isEmpty)

        api.profileResult = .success(WeizhangProfileView(fields: sampleFields(filled: fullProfile)))
        await model.load()
        #expect(model.state.value?.count == 9)
        #expect(model.state.failureMessage == nil)
    }

    @Test("每次打开都重新取：上次没保存的草稿不留着")
    func reopeningDropsOldDrafts() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        model.drafts["name"] = "改了一半"
        #expect(model.canSave)
        await model.load()
        #expect(model.drafts["name"] == "示例举报人")
        #expect(!model.canSave)
    }

    // MARK: 只提交改过的

    @Test("只提交改过的字段：别处刚改过的资料不会被这次保存按旧值盖回去")
    func changeCarriesOnlyEditedFields() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        model.drafts["name"] = "新名字"
        #expect(model.change == WeizhangProfileChange(set: ["name": "新名字"]))
        #expect(model.canSave)
        await model.save()
        #expect(api.savedChanges == [WeizhangProfileChange(set: ["name": "新名字"])])
    }

    @Test("把某一项清空再保存就是清除它")
    func clearingMeansClear() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        model.drafts["mobile"] = "   "
        #expect(model.change == WeizhangProfileChange(clear: ["mobile"]))
        await model.save()
        #expect(api.savedChanges == [WeizhangProfileChange(clear: ["mobile"])])
    }

    @Test("两端的空白不算改动，也不会被存进去")
    func whitespaceIsNotAChange() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        model.drafts["name"] = "  示例举报人  "
        #expect(model.change.isEmpty)
        #expect(!model.canSave)

        model.drafts["token"] = "  FixtureToken_other  "
        #expect(model.change == WeizhangProfileChange(set: ["token": "FixtureToken_other"]))
    }

    @Test("已保存的值两端带着空白：没动它不算改动，改成去掉空白的样子也不算")
    func savedWhitespaceIsNotAChange() async {
        let api = ScriptedWeizhangAPI()
        let saved = fullProfile.merging(["name": "  示例举报人  "]) { _, new in new }
        api.profileResult = .success(WeizhangProfileView(fields: sampleFields(filled: saved)))
        let model = makeModel(api)
        await model.load()
        #expect(model.change.isEmpty)
        model.drafts["name"] = "示例举报人"
        #expect(model.change.isEmpty)
        #expect(!model.canSave)
    }

    @Test("没有改动时保存什么也不做：不发请求")
    func savingNothingSendsNothing() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        let saved = await model.save()
        #expect(!saved)
        #expect(api.savedChanges.isEmpty)
    }

    @Test("改的是没填过的选填项：当作新增")
    func fillingAnOptionalField() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        model.drafts["query_id_card"] = "FixtureQueryId"
        #expect(model.change == WeizhangProfileChange(set: ["query_id_card": "FixtureQueryId"]))
    }

    // MARK: 保存

    @Test("保存成功：提示「已保存」、告诉页面服务器回的资料，草稿以服务器给的为准")
    func saveSucceeds() async {
        let api = ScriptedWeizhangAPI()
        // 服务器把身份证号规整成大写：存下来的和输入的不完全一样。
        api.saveProfileResult = .success(
            WeizhangProfileView(
                fields: sampleFields(filled: fullProfile.merging(["id_card": "12345678901234567X"]) { $1 })))
        let toasts = ToastCenter()
        var reported: [WeizhangProfileView] = []
        let model = makeModel(api, toasts: toasts) { reported.append($0) }
        await model.load()
        model.drafts["id_card"] = "12345678901234567x"
        let saved = await model.save()
        #expect(saved)
        #expect(toastMessages(toasts, .success) == ["已保存"])
        #expect(reported.count == 1)
        #expect(reported.first?.fields.first { $0.key == "id_card" }?.value == "12345678901234567X")
        #expect(model.drafts["id_card"] == "12345678901234567X")
        #expect(!model.canSave)
        #expect(model.failure == nil)
    }

    @Test("保存失败：服务器的原话写在弹层里，填的内容原样留着，改一改能再存")
    func saveFailureKeepsTheDrafts() async {
        let api = ScriptedWeizhangAPI()
        api.saveProfileResult = .failure(ApiError(status: 400, message: "姓名 不正确"))
        let toasts = ToastCenter()
        var reported = 0
        let model = makeModel(api, toasts: toasts) { _ in reported += 1 }
        await model.load()
        model.drafts["name"] = "坏名字"
        let saved = await model.save()
        #expect(!saved)
        #expect(model.failure == "姓名 不正确")
        #expect(model.drafts["name"] == "坏名字")
        #expect(model.canSave)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error).isEmpty, "弹层盖住了提示，原因写在弹层里就够了")
        #expect(reported == 0)

        api.saveProfileResult = nil
        model.drafts["name"] = "好名字"
        #expect(await model.save())
        #expect(model.failure == nil, "再存成功之后，旧的失败原因要消失")
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，弹层里不写这句话")
    func gateRefusalIsNotShown() async {
        let api = ScriptedWeizhangAPI()
        api.saveProfileResult = .failure(gateRefusal)
        let model = makeModel(api)
        await model.load()
        model.drafts["name"] = "新名字"
        #expect(await model.save() == false)
        #expect(model.failure == nil)
    }

    @Test("保存途中再点保存：只发一个请求")
    func doubleSaveSendsOnce() async {
        let api = ScriptedWeizhangAPI()
        api.holdSaveProfile = true
        let model = makeModel(api)
        await model.load()
        model.drafts["name"] = "新名字"
        let first = Task { await model.save() }
        #expect(await eventually { api.heldSaveProfileCount == 1 })
        #expect(model.saving)
        #expect(await model.save() == false)
        #expect(api.savedChanges.count == 1)
        api.releaseSaveProfile()
        #expect(await first.value)
        #expect(!model.saving)
    }
}
