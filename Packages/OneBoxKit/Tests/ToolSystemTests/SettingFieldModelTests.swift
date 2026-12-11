import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 一个设置项的草稿、保存与候选项，逐条对应 Web 的 `SettingField.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingFieldModelTests {
    /// UpdateLog 记下页面被告知了几次「保存成功」、各带什么全貌。
    @MainActor
    final class UpdateLog {
        var payloads: [SettingsPayload] = []
    }

    private let refused = ApiError(status: 400, message: "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文")

    private func make(
        _ item: SettingItem, api: ScriptedSystemAPI = ScriptedSystemAPI(), toasts: ToastCenter = ToastCenter(),
        log: UpdateLog = UpdateLog()
    ) -> SettingFieldModel {
        SettingFieldModel(setting: item, api: api, toasts: toasts, onUpdated: { log.payloads.append($0) })
    }

    // MARK: 还没设过的密钥

    @Test("还没设过：框是空的，输入之前不能保存")
    func unsetSecretStartsEmptyAndCannotBeSaved() {
        let field = make(apiKey)
        #expect(field.draft.isEmpty)
        #expect(!field.canSave)
        field.draft = secretValue
        #expect(field.canSave)
    }

    @Test("保存敲进去的内容：只提交这一项，告诉页面，框里仍显示它，提示已保存")
    func savesWhatWasTyped() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(apiKeySet))])
        let toasts = ToastCenter()
        let log = UpdateLog()
        let field = make(apiKey, api: api, toasts: toasts, log: log)
        field.draft = secretValue

        await field.save()

        #expect(api.updateCalls == [SettingsChange(values: ["deepseek.api_key": secretValue])])
        #expect(log.payloads == [payloadOf(apiKeySet)])
        #expect(field.draft == secretValue)
        #expect(field.failure == nil)
        #expect(toastMessages(toasts, .success) == ["已保存"])
    }

    @Test("空白的框，怎么提交都不发请求")
    func aBlankBoxSendsNothing() async {
        let api = ScriptedSystemAPI()
        let field = make(apiKey, api: api)
        for blank in ["", "   ", "\n\t "] {
            field.draft = blank
            #expect(!field.canSave)
            await field.save()
        }
        #expect(api.updateCalls.isEmpty)
    }

    // MARK: 已经设过的密钥

    @Test("设过的密钥直接显示在框里，没有单独的「替换」「清除」按钮可说，保存记录在 setting 里")
    func setSecretShowsItsValue() {
        let field = make(apiKeySet)
        #expect(field.draft == secretValue)
        #expect(!field.canSave, "没改过就没有可保存的")
    }

    @Test("改框里的字再保存就是替换")
    func replacesByEditingAndSaving() async {
        let replaced = setting(
            "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(update: [.value(payloadOf(replaced))])
        let field = make(apiKeySet, api: api)
        field.draft = "FixtureSecret_new"

        await field.save()

        #expect(api.updateCalls == [SettingsChange(values: ["deepseek.api_key": "FixtureSecret_new"])])
        #expect(field.draft == "FixtureSecret_new")
    }

    @Test("清空后保存就是清除：只发 reset，框里保持空，提示已清除")
    func emptyingAndSavingClears() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(apiKey))])
        let toasts = ToastCenter()
        let field = make(apiKeySet, api: api, toasts: toasts)
        field.draft = ""

        #expect(field.canSave, "清空也算一处改动")
        await field.save()

        #expect(api.updateCalls == [SettingsChange(resets: ["deepseek.api_key"])])
        #expect(field.draft.isEmpty)
        #expect(toastMessages(toasts, .success) == ["已清除"])
    }

    @Test("只有空格的框按清空算")
    func onlySpacesCountsAsEmptied() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(apiKey))])
        let field = make(apiKeySet, api: api)
        field.draft = "   "

        await field.save()

        #expect(api.updateCalls == [SettingsChange(resets: ["deepseek.api_key"])])
    }

    @Test("清除失败：原状不变，可以再试")
    func clearingThatFailsStaysReadyToTryAgain() async {
        let api = ScriptedSystemAPI(update: [.failure(ApiError(status: 500, message: "服务器开小差了"))])
        let field = make(apiKeySet, api: api)
        field.draft = ""

        await field.save()

        #expect(field.failure == "服务器开小差了")
        #expect(field.draft.isEmpty)
        #expect(field.canSave)
        #expect(!field.isSaving)
    }

    // MARK: 文本设置

    @Test("只有真的改了才能保存：和现值一样（首尾空白不算）就没有可保存的")
    func canBeSavedOnlyAfterARealChange() {
        let field = make(model)
        #expect(!field.canSave)
        field.draft = "deepseek-reasoner"
        #expect(field.canSave)
        field.draft = "  deepseek-chat  "
        #expect(!field.canSave)
    }

    @Test("保存后框里是服务器存下的值，页面拿到整份新状态")
    func savesAndShowsWhatTheServerNowSays() async {
        let saved = payloadOf(modelSaved)
        let api = ScriptedSystemAPI(update: [.value(saved)])
        let toasts = ToastCenter()
        let log = UpdateLog()
        let field = make(model, api: api, toasts: toasts, log: log)
        field.draft = "deepseek-reasoner"

        await field.save()

        #expect(api.updateCalls == [SettingsChange(values: ["deepseek.model": "deepseek-reasoner"])])
        #expect(log.payloads == [saved])
        #expect(field.draft == "deepseek-reasoner")
        #expect(toastMessages(toasts, .success) == ["已保存"])
    }

    @Test("敲进去的首尾空白原样交给服务器，框里换成它去掉空白后存下的值")
    func putsTheValueTheServerKeptIntoTheBox() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(modelSaved))])
        let field = make(model, api: api)
        field.draft = "  deepseek-reasoner  "

        await field.save()

        #expect(api.updateCalls == [SettingsChange(values: ["deepseek.model": "  deepseek-reasoner  "])])
        #expect(field.draft == "deepseek-reasoner")
    }

    @Test("清空后保存回到默认值：框里又是默认值，提示已恢复默认")
    func goesBackToTheDefaultWhenEmptied() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(model))])
        let toasts = ToastCenter()
        let field = make(modelSaved, api: api, toasts: toasts)
        field.draft = ""

        await field.save()

        #expect(api.updateCalls == [SettingsChange(resets: ["deepseek.model"])])
        #expect(field.draft == "deepseek-chat")
        #expect(toastMessages(toasts, .success) == ["已恢复默认"])
    }

    @Test("没有默认值可回的，清空就是清除")
    func isClearedRatherThanRestoredWhenThereIsNoDefault() async {
        let note = setting(
            "deepseek.model", value: "x", defaultValue: "", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(update: [.value(payloadOf(setting("deepseek.model")))])
        let toasts = ToastCenter()
        let field = make(note, api: api, toasts: toasts)
        field.draft = ""

        await field.save()

        #expect(toastMessages(toasts, .success) == ["已清除"])
    }

    // MARK: 一键恢复默认（iOS 独有）

    @Test("恢复默认：不看框里敲了什么，直接发 reset，框里回到默认值")
    func restoreDefaultIgnoresTheDraft() async {
        let api = ScriptedSystemAPI(update: [.value(payloadOf(model))])
        let toasts = ToastCenter()
        let field = make(modelSaved, api: api, toasts: toasts)
        field.draft = "敲了一半的字"

        await field.restoreDefault()

        #expect(api.updateCalls == [SettingsChange(resets: ["deepseek.model"])])
        #expect(field.draft == "deepseek-chat")
        #expect(toastMessages(toasts, .success) == ["已恢复默认"])
    }

    @Test("恢复默认只对保存过、又有默认值的项有效：其余什么也不做")
    func restoreDefaultOnlyWhereItMakesSense() async {
        let api = ScriptedSystemAPI()
        for item in [model, apiKeySet, apiKey] {
            await make(item, api: api).restoreDefault()
        }
        #expect(api.updateCalls.isEmpty)
    }

    @Test("恢复默认失败：写在输入框下面，不弹提示")
    func restoreDefaultFailureGoesUnderTheBox() async {
        let api = ScriptedSystemAPI(update: [.failure(ApiError(status: 500, message: "服务器开小差了"))])
        let toasts = ToastCenter()
        let field = make(modelSaved, api: api, toasts: toasts)

        await field.restoreDefault()

        #expect(field.failure == "服务器开小差了")
        #expect(toasts.toasts.isEmpty)
    }

    // MARK: 保存失败

    @Test("失败写在输入框下面，敲的字留着，不弹提示，也不告诉页面")
    func failureGoesUnderTheBox() async {
        let api = ScriptedSystemAPI(update: [.failure(refused)])
        let toasts = ToastCenter()
        let log = UpdateLog()
        let field = make(apiKey, api: api, toasts: toasts, log: log)
        field.draft = "sk bad value"

        await field.save()

        #expect(field.failure == refused.message)
        #expect(field.draft == "sk bad value")
        #expect(!field.isSaving)
        #expect(field.canSave, "可以改一改再试")
        #expect(log.payloads.isEmpty)
        #expect(toasts.toasts.isEmpty)
    }

    @Test("不是服务器说的失败，不替它复述：只给兜底的话")
    func aFailureThatIsNotTheServersGetsTheFallback() async {
        let api = ScriptedSystemAPI(update: [.failure(URLError(.badServerResponse))])
        let field = make(apiKey, api: api)
        field.draft = secretValue

        await field.save()

        #expect(field.failure == "出错了，请稍后重试")
    }

    @Test("下一次保存成功，旧的抱怨就没了")
    func forgetsTheComplaintOnceTheNextTryWorks() async {
        let api = ScriptedSystemAPI(update: [.failure(refused), .value(payloadOf(apiKeySet))])
        let field = make(apiKey, api: api)
        field.draft = "sk bad value"
        await field.save()
        #expect(field.failure != nil)

        field.draft = secretValue
        await field.save()

        #expect(field.failure == nil)
        #expect(api.updateCalls.last == SettingsChange(values: ["deepseek.api_key": secretValue]))
    }

    @Test("保存的时候再点保存不会发第二个请求，按钮也说在忙")
    func busyWhileSaving() async {
        let api = ScriptedSystemAPI(update: [.hold])
        let field = make(apiKey, api: api)
        field.draft = secretValue
        let first = Task { await field.save() }
        #expect(await eventually { api.updateScript.heldCount == 1 })
        #expect(field.isSaving)

        await field.save()

        #expect(api.updateCalls.count == 1)
        api.updateScript.release(with: .success(payloadOf(apiKeySet)))
        await first.value
        #expect(!field.isSaving)
    }

    @Test("同一刻进来两次保存，也只发一个请求")
    func savesOnceEvenWhenTwoSubmissionsLandInTheSameTick() async {
        let api = ScriptedSystemAPI(update: [.hold])
        let field = make(apiKey, api: api)
        field.draft = secretValue
        let first = Task { await field.save() }
        let second = Task { await field.save() }
        #expect(await eventually { api.updateScript.heldCount >= 1 })
        await second.value

        #expect(api.updateCalls.count == 1)
        api.updateScript.release(with: .success(payloadOf(apiKeySet)))
        await first.value
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，输入框下不写这句话")
    func aGateRefusalIsLeftToTheAuthFlow() async {
        let api = ScriptedSystemAPI(update: [.failure(ApiError(status: 401, message: "请先登录"))])
        let toasts = ToastCenter()
        let field = make(apiKey, api: api, toasts: toasts)
        field.draft = secretValue

        await field.save()

        #expect(field.failure == nil)
        #expect(!field.isSaving)
        #expect(toasts.toasts.isEmpty)
    }

    @Test("取消不算失败")
    func cancellationIsNotAFailure() async {
        let api = ScriptedSystemAPI(update: [.failure(CancellationError())])
        let field = make(apiKey, api: api)
        field.draft = secretValue

        await field.save()

        #expect(field.failure == nil)
        #expect(!field.isSaving)
    }

    // MARK: 别处保存之后

    @Test("收下新状态只换 setting，不碰框里的字：别的框里敲了一半的内容不会因为这一项保存了就丢")
    func adoptingKeepsTheDraft() {
        let field = make(model)
        field.draft = "敲了一半"

        field.adopt(modelSaved)

        #expect(field.setting == modelSaved)
        #expect(field.draft == "敲了一半")
        #expect(field.canSave)
    }

    // MARK: 候选项

    @Test("取候选项按目录里的名字，取到后菜单第一项是「（未设置）」，状态行写项数")
    func loadsChoicesByTheNameInTheCatalogue() async {
        let api = ScriptedSystemAPI(options: [.value(ranking)])
        let field = make(choice, api: api)
        #expect(field.choicesState == .loading)

        await field.loadChoices()

        #expect(api.optionsCalls == ["openrouter-models"])
        #expect(field.choicesState == .ok)
        #expect(field.menuChoices.map(\.label) == ["（未设置）", "Acme: Foo (free)", "Acme: Bar"])
        #expect(field.menuChoices.map(\.value) == ["", "acme/foo:free", "acme/bar"])
        #expect(field.choiceStatus == "共 2 项")
        #expect(field.draft.isEmpty)
    }

    @Test("没有候选项来源的普通设置不取")
    func anOrdinarySettingHasNoListToFetch() async {
        let api = ScriptedSystemAPI()
        await make(model, api: api).loadChoices()
        #expect(api.optionsCalls.isEmpty)
    }

    @Test("已保存的值掉出了候选项：留着，菜单里注明不在候选项里，也不能当成有改动")
    func keepsASavedValueThatDroppedOffTheList() async {
        let api = ScriptedSystemAPI(options: [.value(ranking)])
        let dropped = setting(
            "openrouter.model", value: "old/gone", optionsFrom: "openrouter-models", configured: true,
            updatedAt: savedAt, updatedBy: alice)
        let field = make(dropped, api: api)

        await field.loadChoices()

        #expect(
            field.menuChoices.map(\.label) == [
                "（未设置）", "old/gone（不在候选项里）", "Acme: Foo (free)", "Acme: Bar",
            ])
        #expect(field.draft == "old/gone")
        #expect(!field.canSave)
    }

    @Test("候选项还没回来：已保存的值照原样显示，状态行说在加载")
    func showsTheSavedValueWhileTheListIsNotThereYet() async {
        let api = ScriptedSystemAPI(options: [.hold])
        let field = make(choiceSaved, api: api)
        let loading = Task { await field.loadChoices() }
        #expect(await eventually { api.optionsScript.heldCount == 1 })

        #expect(field.menuChoices.map(\.label) == ["（未设置）", "acme/foo:free"])
        #expect(field.draft == "acme/foo:free")
        #expect(field.choiceStatus == "正在加载候选项…")

        api.optionsScript.release(with: .success(ranking))
        await loading.value
    }

    @Test("从菜单里选只是填进框里：不保存，选了别的才有可保存的，发的就是选的那个值")
    func pickingOnlyFillsTheBox() async {
        let saved = payloadOf(setting("openrouter.model", value: "acme/bar", optionsFrom: "openrouter-models"))
        let api = ScriptedSystemAPI(update: [.value(saved)], options: [.value(ranking)])
        let field = make(choiceSaved, api: api)
        await field.loadChoices()
        #expect(!field.canSave)

        field.pick("acme/bar")

        #expect(field.draft == "acme/bar")
        #expect(api.updateCalls.isEmpty, "选中只是填进框里")
        #expect(field.canSave)
        await field.save()
        #expect(api.updateCalls == [SettingsChange(values: ["openrouter.model": "acme/bar"])])
    }

    @Test("选「（未设置）」再保存就是清除")
    func choosingUnsetClears() async {
        let api = ScriptedSystemAPI(
            update: [.value(payloadOf(setting("openrouter.model", optionsFrom: "openrouter-models")))],
            options: [.value(ranking)])
        let toasts = ToastCenter()
        let field = make(choiceSaved, api: api, toasts: toasts)
        await field.loadChoices()

        field.pick("")
        await field.save()

        #expect(api.updateCalls == [SettingsChange(resets: ["openrouter.model"])])
        #expect(field.draft.isEmpty)
        #expect(toastMessages(toasts, .success) == ["已清除"])
    }

    @Test("保存失败写在输入框下面，选的值留着")
    func choiceSaveFailureKeepsTheChoice() async {
        let api = ScriptedSystemAPI(
            update: [.failure(ApiError(status: 500, message: "服务器开小差了"))], options: [.value(ranking)])
        let field = make(choice, api: api)
        await field.loadChoices()
        field.pick("acme/bar")

        await field.save()

        #expect(field.failure == "服务器开小差了")
        #expect(field.draft == "acme/bar")
    }

    @Test("榜单取不到而降级时：状态行带上服务器的说明和项数，不是故障，已保存的值也留着")
    func degradationNoteComesWithTheList() async {
        let note = "「系统管理」里还没有设置 OpenRouter 的 API Key，未纳入近 7 天调用量，已只按性能指数排序。"
        let api = ScriptedSystemAPI(
            options: [.value(options([OptionChoice(value: "nvidia/foo:free", label: "NVIDIA: Foo")], message: note))])
        let field = make(choiceSaved, api: api)

        await field.loadChoices()

        #expect(field.choiceStatus == "\(note)共 1 项")
        #expect(field.choicesState == .ok, "降级不是故障：不用红字")
        #expect(
            field.menuChoices.map(\.label) == ["（未设置）", "acme/foo:free（不在候选项里）", "NVIDIA: Foo"])
    }

    @Test("服务商那头取不到：状态行是原因，菜单只剩「（未设置）」")
    func providerFailureIsTheReason() async {
        let reason = "连不上 OpenRouter，请检查服务器的网络或代理"
        let api = ScriptedSystemAPI(options: [.value(options([], state: .failed, message: reason))])
        let field = make(choice, api: api)

        await field.loadChoices()

        #expect(field.choicesState == .failed)
        #expect(field.choiceStatus == reason)
        #expect(field.menuChoices.map(\.label) == ["（未设置）"])
    }

    @Test("我们自己的服务器答不上来，也是原因")
    func ourOwnServerNotAnsweringIsTheReasonToo() async {
        let api = ScriptedSystemAPI(options: [.failure(networkDown)])
        let field = make(choice, api: api)

        await field.loadChoices()

        #expect(field.choicesState == .failed)
        #expect(field.choiceStatus == "网络连接失败，请检查网络后重试")
    }

    @Test("重新加载：新的候选项替换旧的，失败的标记也没了")
    func reloadingReplacesTheOldList() async {
        let api = ScriptedSystemAPI(
            options: [.value(options([], state: .failed, message: "连不上 OpenRouter，请检查服务器的网络或代理")), .value(ranking)])
        let field = make(choice, api: api)
        await field.loadChoices()
        #expect(field.choicesState == .failed)

        await field.loadChoices()

        #expect(api.optionsCalls.count == 2)
        #expect(field.choicesState == .ok)
        #expect(field.menuChoices.map(\.label) == ["（未设置）", "Acme: Foo (free)", "Acme: Bar"])
    }

    @Test("重新加载时旧的候选项留着，用户已经选下的值也不会因此掉")
    func reloadingKeepsTheListAndTheChoice() async {
        let api = ScriptedSystemAPI(options: [.value(ranking), .hold])
        let field = make(choice, api: api)
        await field.loadChoices()
        field.pick("acme/bar")

        let again = Task { await field.loadChoices() }
        #expect(await eventually { api.optionsScript.heldCount == 1 })
        #expect(field.menuChoices.map(\.value) == ["", "acme/foo:free", "acme/bar"], "旧的留着，菜单不闪")
        #expect(field.choicesState == .loading)
        api.optionsScript.release(with: .success(ranking))
        await again.value

        #expect(field.draft == "acme/bar")
    }

    @Test("换了 Key 重取候选项：晚到的旧答案不会盖掉新的")
    func aLateAnswerForTheOldKeyNeverLands() async {
        let fresh = options([OptionChoice(value: "new/key-model", label: "New: Key Model")])
        let api = ScriptedSystemAPI(options: [.hold, .value(fresh)])
        let field = make(choice, api: api)
        let old = Task { await field.loadChoices() }
        #expect(await eventually { api.optionsScript.heldCount == 1 })

        await field.loadChoices()
        api.optionsScript.release(with: .success(ranking))
        await old.value

        #expect(api.optionsCalls.count == 2)
        #expect(field.menuChoices.map(\.label) == ["（未设置）", "New: Key Model"])
        #expect(field.choicesState == .ok)
    }

    @Test("晚到的旧失败也盖不掉新的成功")
    func aLateFailureForTheOldKeyNeverLandsEither() async {
        let api = ScriptedSystemAPI(options: [.hold, .value(ranking)])
        let field = make(choice, api: api)
        let old = Task { await field.loadChoices() }
        #expect(await eventually { api.optionsScript.heldCount == 1 })

        await field.loadChoices()
        api.optionsScript.release(with: .failure(networkDown))
        await old.value

        #expect(field.choicesState == .ok)
        #expect(field.menuChoices.count == 3)
    }
}
