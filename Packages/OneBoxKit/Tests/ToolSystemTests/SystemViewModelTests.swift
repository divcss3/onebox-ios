import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 整个设置页：读取、分组、保存之后整份换新、余额与候选项什么时候查，逐条对应 Web 的 `SystemView.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SystemViewModelTests {
    // MARK: 样例

    private let deepseekKey = setting(
        "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret)
    private let openrouterKey = setting(
        "openrouter.api_key", label: "API Key", description: "在 OpenRouter 的 Keys 页创建。", kind: .secret)
    private let passphrase = setting(
        "backup.passphrase", label: "备份口令", description: "至少 12 位。", kind: .secret, value: "FixtureSecret_pass",
        configured: true, updatedAt: savedAt, updatedBy: alice)

    /// providers 是两个服务商组（各有余额）加一个没有余额的备份组：DeepSeek 的模型是普通文本，OpenRouter 的模型是候选项。
    private func providers(
        deepseekKey: SettingItem? = nil, openrouterKey: SettingItem? = nil, modelItem: SettingItem? = nil
    ) -> SettingsPayload {
        payload(
            group("deepseek", balance: true, [deepseekKey ?? self.deepseekKey, modelItem ?? model]),
            group(
                "openrouter", title: "OpenRouter", balance: true,
                [openrouterKey ?? self.openrouterKey, choice]),
            group("backup", title: "异地备份", [passphrase]))
    }

    private func make(
        _ api: ScriptedSystemAPI, toasts: ToastCenter = ToastCenter()
    ) -> SystemViewModel {
        SystemViewModel(context: systemContext(toasts: toasts), api: api)
    }

    // MARK: 读取

    @Test("读到之前是「正在加载」，没有任何分组")
    func loadingBeforeTheServerAnswers() {
        let vm = make(ScriptedSystemAPI())
        #expect(vm.state.isLoading)
        #expect(vm.groups.isEmpty)
    }

    @Test("读到后分组的顺序就是服务器给的顺序，每组带着它的设置项")
    func listsTheGroupsInTheServersOrder() async {
        let vm = make(ScriptedSystemAPI(settings: [.value(providers())]))

        await vm.load()

        #expect(vm.groups.map(\.id) == ["deepseek", "openrouter", "backup"])
        #expect(vm.groups.map(\.group.title) == ["DeepSeek", "OpenRouter", "异地备份"])
        #expect(vm.group(id: "openrouter")?.fields.map(\.id) == ["openrouter.api_key", "openrouter.model"])
        #expect(vm.group(id: "nope") == nil)
    }

    @Test("一组设置都没有也不报错，只是没有分组")
    func nothingToSetIsNotAnError() async {
        let vm = make(ScriptedSystemAPI(settings: [.value(SettingsPayload(groups: []))]))
        await vm.load()
        #expect(vm.state.value?.isEmpty == true)
        #expect(vm.state.failureMessage == nil)
    }

    @Test("读失败：写服务器的原话；重试读到了就换成分组")
    func loadFailureThenRetry() async {
        let api = ScriptedSystemAPI(settings: [.failure(networkDown), .value(providers())])
        let vm = make(api)

        await vm.load()
        #expect(vm.state.failureMessage == "网络连接失败，请检查网络后重试")
        #expect(vm.groups.isEmpty)

        await vm.load()
        #expect(vm.state.failureMessage == nil)
        #expect(vm.groups.count == 3)
    }

    @Test("第一次出现才读一次：退回根页面再出现不重读，没保存的输入才不会被冲掉")
    func loadsOnlyOnTheFirstAppearance() async {
        let api = ScriptedSystemAPI(settings: [.value(providers())])
        let vm = make(api)

        await vm.loadIfNeeded()
        await vm.loadIfNeeded()

        #expect(api.settingsCalls == 1)
    }

    @Test("被取消的读取不算读过：下次出现再读，页面不会一直停在「正在加载」")
    func aCancelledLoadIsNotCountedAsDone() async {
        let api = ScriptedSystemAPI(settings: [.failure(CancellationError()), .value(providers())])
        let vm = make(api)

        await vm.loadIfNeeded()
        #expect(vm.state.isLoading)
        await vm.loadIfNeeded()

        #expect(api.settingsCalls == 2)
        #expect(vm.groups.count == 3)
    }

    @Test("读取是静默的：失败不弹提示")
    func loadFailureDoesNotToast() async {
        let toasts = ToastCenter()
        let vm = make(ScriptedSystemAPI(settings: [.failure(networkDown)]), toasts: toasts)
        await vm.load()
        #expect(toasts.toasts.isEmpty)
    }

    // MARK: 保存之后

    @Test("保存一项之后整份设置换成服务器回的新状态，连密钥的新值也在里面")
    func savingShowsTheNewState() async throws {
        let newKey = setting(
            "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(settings: [.value(providers())], update: [.value(providers(deepseekKey: newKey))])
        let vm = make(api)
        await vm.load()
        let deepseekGroup = try #require(vm.group(id: "deepseek"))
        deepseekGroup.field(for: "deepseek.api_key")?.draft = "FixtureSecret_new"

        await deepseekGroup.save()

        let field = try #require(deepseekGroup.field(for: "deepseek.api_key"))
        #expect(deepseekGroup.group.settings.first == newKey)
        #expect(field.setting == newKey)
        #expect(field.draft == "FixtureSecret_new")
    }

    @Test("保存一项时，别的框里还没保存的字不受影响")
    func savingKeepsWhatWasTypedInTheOtherBoxes() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(providers())], update: [.value(providers(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let deepseek = try #require(vm.group(id: "deepseek"))
        let other = try #require(vm.group(id: "backup")?.fields.first)
        other.draft = "敲了一半"
        deepseek.field(for: "deepseek.model")?.draft = "deepseek-reasoner"

        await deepseek.save()

        #expect(other.draft == "敲了一半")
        #expect(vm.group(id: "backup")?.dirty == true)
    }

    @Test("保存换回整份设置，各组各项沿用原来的模型：页面上的控件不会被换掉")
    func modelsAreReusedByKey() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(providers())], update: [.value(providers(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let groupsBefore = vm.groups
        let fieldsBefore = groupsBefore.flatMap(\.fields)
        let deepseekGroup = try #require(vm.group(id: "deepseek"))
        deepseekGroup.field(for: "deepseek.model")?.draft = "deepseek-reasoner"

        await deepseekGroup.save()

        #expect(vm.groups.count == groupsBefore.count)
        for (before, after) in zip(groupsBefore, vm.groups) { #expect(before === after) }
        let fieldsAfter = vm.groups.flatMap(\.fields)
        for (before, after) in zip(fieldsBefore, fieldsAfter) { #expect(before === after) }
    }

    @Test("一项保存失败，别的设置不动：整份设置不换，也不告诉页面")
    func failedSaveLeavesTheOthersAlone() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(providers())], update: [.failure(ApiError(status: 400, message: "模型 不能为空"))])
        let vm = make(api)
        await vm.load()
        let before = vm.groups.map(\.group)
        let deepseekGroup = try #require(vm.group(id: "deepseek"))
        deepseekGroup.field(for: "deepseek.model")?.draft = "x"

        await deepseekGroup.save()

        #expect(deepseekGroup.error(for: "deepseek.model") == "模型 不能为空")
        #expect(vm.groups.map(\.group) == before)
    }

    @Test("服务器换了版本不再给某一组：保存之后那一组随之消失；新增的组补上")
    func groupsFollowTheServersNewState() async throws {
        let shrunk = payload(group("deepseek", balance: true, [deepseekKey, modelSaved]))
        let api = ScriptedSystemAPI(settings: [.value(providers())], update: [.value(shrunk)])
        let vm = make(api)
        await vm.load()
        let deepseekGroup = try #require(vm.group(id: "deepseek"))
        deepseekGroup.field(for: "deepseek.model")?.draft = "deepseek-reasoner"

        await deepseekGroup.save()

        #expect(vm.groups.map(\.id) == ["deepseek"])
        #expect(vm.group(id: "openrouter") == nil)
    }

    // MARK: 余额与候选项什么时候查

    @Test("读到设置时不查余额也不查候选项：走进那一组才查")
    func nothingIsLookedUpBeforeAGroupIsOpened() async {
        let api = ScriptedSystemAPI(settings: [.value(providers())])
        let vm = make(api)

        await vm.load()

        #expect(api.balanceCalls.isEmpty)
        #expect(api.optionsCalls.isEmpty)
    }

    @Test("走进有余额的组：查这一组的余额，查一次；退回再进来不重查")
    func openingAProviderGroupLooksUpItsBalance() async throws {
        let api = ScriptedSystemAPI(settings: [.value(providers())])
        let vm = make(api)
        await vm.load()
        let deepseek = try #require(vm.group(id: "deepseek"))

        deepseek.start()
        deepseek.start()

        #expect(await eventually { deepseek.balance?.view != nil })
        #expect(api.balanceCalls == ["deepseek"])
        #expect(api.optionsCalls.isEmpty, "DeepSeek 没有候选项")
    }

    @Test("走进有候选项来源的设置所在的组：按目录里的名字取一次候选项")
    func openingAGroupWithAListFetchesIt() async throws {
        let api = ScriptedSystemAPI(settings: [.value(providers())])
        let vm = make(api)
        await vm.load()
        let openrouter = try #require(vm.group(id: "openrouter"))

        openrouter.start()

        #expect(await eventually { openrouter.fields.last?.choicesState == .ok })
        #expect(api.optionsCalls == ["openrouter-models"])
        #expect(api.balanceCalls == ["openrouter"])
    }

    @Test("没有余额的组：不查余额")
    func aGroupWithoutBalanceAsksForNone() async throws {
        let api = ScriptedSystemAPI(settings: [.value(providers())])
        let vm = make(api)
        await vm.load()
        let backup = try #require(vm.group(id: "backup"))

        backup.start()
        // 没有可等的事：给可能被误发的请求一点机会冒出来。
        try? await Task.sleep(for: .milliseconds(50))

        #expect(backup.balance == nil)
        #expect(api.balanceCalls.isEmpty)
        #expect(api.optionsCalls.isEmpty)
    }

    @Test("保存了这一组的 Key：这一组的余额与候选项重查，别的组不受牵连")
    func savingTheKeyLooksAgainAtThatGroupOnly() async throws {
        let newKey = setting(
            "openrouter.api_key", label: "API Key", description: "在 OpenRouter 的 Keys 页创建。", kind: .secret,
            value: "FixtureSecret_or_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(
            settings: [.value(providers())], update: [.value(providers(openrouterKey: newKey))])
        let vm = make(api)
        await vm.load()
        let deepseek = try #require(vm.group(id: "deepseek"))
        let openrouter = try #require(vm.group(id: "openrouter"))
        deepseek.start()
        openrouter.start()
        #expect(await eventually { api.balanceCalls.count == 2 && api.optionsCalls.count == 1 })
        openrouter.field(for: "openrouter.api_key")?.draft = "FixtureSecret_or_new"

        await openrouter.save()

        #expect(await eventually { api.balanceCalls.count == 3 && api.optionsCalls.count == 2 })
        #expect(api.balanceCalls.sorted() == ["deepseek", "openrouter", "openrouter"])
        #expect(api.optionsCalls == ["openrouter-models", "openrouter-models"])
    }

    @Test("保存的不是密钥：不重查")
    func savingSomethingThatIsNotAKeyDoesNotLookAgain() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(providers())], update: [.value(providers(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let deepseek = try #require(vm.group(id: "deepseek"))
        deepseek.start()
        #expect(await eventually { api.balanceCalls.count == 1 })
        deepseek.field(for: "deepseek.model")?.draft = "deepseek-reasoner"

        await deepseek.save()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(api.updateCalls.count == 1)
        #expect(api.balanceCalls == ["deepseek"])
        #expect(api.optionsCalls.isEmpty)
    }

    @Test("用户还没走进的组，密钥变了也不去查：等走进去时再查")
    func aGroupNobodyHasOpenedIsNotQueriedWhenItsKeyChanges() async throws {
        let newKey = setting(
            "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_ds_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        // 在 OpenRouter 组里保存，回来的全貌里 DeepSeek 的 Key 也变了（比如别的管理员改的）。
        let api = ScriptedSystemAPI(
            settings: [.value(providers())],
            update: [
                .value(
                    providers(
                        deepseekKey: newKey,
                        openrouterKey: setting("openrouter.api_key", kind: .secret, value: "FixtureSecret_x")))
            ])
        let vm = make(api)
        await vm.load()
        let openrouter = try #require(vm.group(id: "openrouter"))
        openrouter.start()
        #expect(await eventually { api.balanceCalls.count == 1 })
        openrouter.field(for: "openrouter.api_key")?.draft = "FixtureSecret_x"

        await openrouter.save()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(api.balanceCalls.filter { $0 == "deepseek" }.isEmpty)
        let deepseek = try #require(vm.group(id: "deepseek"))
        deepseek.start()
        #expect(await eventually { api.balanceCalls.contains("deepseek") })
    }
}
