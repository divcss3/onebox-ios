import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 整个设置页：读取、分组、保存之后整份换新、余额什么时候查，逐条对应 Web 的 `SystemView.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SystemViewModelTests {
    // MARK: 样例

    private let passphrase = setting(
        "backup.passphrase", label: "备份口令", description: "至少 12 位。", kind: .secret, value: "FixtureSecret_pass",
        configured: true, updatedAt: savedAt, updatedBy: alice)

    /// groups 是 Agent 组（带余额）加一个没有余额的备份组。
    private func groups(apiKeyItem: SettingItem? = nil, modelItem: SettingItem? = nil) -> SettingsPayload {
        payload(
            group("agent", balance: true, [apiKeyItem ?? apiKey, modelItem ?? model]),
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
        let vm = make(ScriptedSystemAPI(settings: [.value(groups())]))

        await vm.load()

        #expect(vm.groups.map(\.id) == ["agent", "backup"])
        #expect(vm.groups.map(\.group.title) == ["Agent", "异地备份"])
        #expect(vm.group(id: "agent")?.fields.map(\.id) == ["agent.deepseek_api_key", "agent.deepseek_model"])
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
        let api = ScriptedSystemAPI(settings: [.failure(networkDown), .value(groups())])
        let vm = make(api)

        await vm.load()
        #expect(vm.state.failureMessage == "网络连接失败，请检查网络后重试")
        #expect(vm.groups.isEmpty)

        await vm.load()
        #expect(vm.state.failureMessage == nil)
        #expect(vm.groups.count == 2)
    }

    @Test("第一次出现才读一次：退回根页面再出现不重读，没保存的输入才不会被冲掉")
    func loadsOnlyOnTheFirstAppearance() async {
        let api = ScriptedSystemAPI(settings: [.value(groups())])
        let vm = make(api)

        await vm.loadIfNeeded()
        await vm.loadIfNeeded()

        #expect(api.settingsCalls == 1)
    }

    @Test("被取消的读取不算读过：下次出现再读，页面不会一直停在「正在加载」")
    func aCancelledLoadIsNotCountedAsDone() async {
        let api = ScriptedSystemAPI(settings: [.failure(CancellationError()), .value(groups())])
        let vm = make(api)

        await vm.loadIfNeeded()
        #expect(vm.state.isLoading)
        await vm.loadIfNeeded()

        #expect(api.settingsCalls == 2)
        #expect(vm.groups.count == 2)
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
            "agent.deepseek_api_key", label: "DeepSeek API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(settings: [.value(groups())], update: [.value(groups(apiKeyItem: newKey))])
        let vm = make(api)
        await vm.load()
        let agentGroup = try #require(vm.group(id: "agent"))
        agentGroup.field(for: "agent.deepseek_api_key")?.draft = "FixtureSecret_new"

        await agentGroup.save()

        let field = try #require(agentGroup.field(for: "agent.deepseek_api_key"))
        #expect(agentGroup.group.settings.first == newKey)
        #expect(field.setting == newKey)
        #expect(field.draft == "FixtureSecret_new")
    }

    @Test("保存一项时，别的框里还没保存的字不受影响")
    func savingKeepsWhatWasTypedInTheOtherBoxes() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(groups())], update: [.value(groups(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let agent = try #require(vm.group(id: "agent"))
        let other = try #require(vm.group(id: "backup")?.fields.first)
        other.draft = "敲了一半"
        agent.field(for: "agent.deepseek_model")?.draft = "deepseek-reasoner"

        await agent.save()

        #expect(other.draft == "敲了一半")
        #expect(vm.group(id: "backup")?.dirty == true)
    }

    @Test("保存换回整份设置，各组各项沿用原来的模型：页面上的控件不会被换掉")
    func modelsAreReusedByKey() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(groups())], update: [.value(groups(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let groupsBefore = vm.groups
        let fieldsBefore = groupsBefore.flatMap(\.fields)
        let agentGroup = try #require(vm.group(id: "agent"))
        agentGroup.field(for: "agent.deepseek_model")?.draft = "deepseek-reasoner"

        await agentGroup.save()

        #expect(vm.groups.count == groupsBefore.count)
        for (before, after) in zip(groupsBefore, vm.groups) { #expect(before === after) }
        let fieldsAfter = vm.groups.flatMap(\.fields)
        for (before, after) in zip(fieldsBefore, fieldsAfter) { #expect(before === after) }
    }

    @Test("一项保存失败，别的设置不动：整份设置不换，也不告诉页面")
    func failedSaveLeavesTheOthersAlone() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(groups())], update: [.failure(ApiError(status: 400, message: "DeepSeek 模型 不能为空"))])
        let vm = make(api)
        await vm.load()
        let before = vm.groups.map(\.group)
        let agentGroup = try #require(vm.group(id: "agent"))
        agentGroup.field(for: "agent.deepseek_model")?.draft = "x"

        await agentGroup.save()

        #expect(agentGroup.error(for: "agent.deepseek_model") == "DeepSeek 模型 不能为空")
        #expect(vm.groups.map(\.group) == before)
    }

    @Test("服务器换了版本不再给某一组：保存之后那一组随之消失；新增的组补上")
    func groupsFollowTheServersNewState() async throws {
        let shrunk = payload(group("agent", balance: true, [apiKey, modelSaved]))
        let api = ScriptedSystemAPI(settings: [.value(groups())], update: [.value(shrunk)])
        let vm = make(api)
        await vm.load()
        let agentGroup = try #require(vm.group(id: "agent"))
        agentGroup.field(for: "agent.deepseek_model")?.draft = "deepseek-reasoner"

        await agentGroup.save()

        #expect(vm.groups.map(\.id) == ["agent"])
        #expect(vm.group(id: "backup") == nil)
    }

    // MARK: 余额什么时候查

    @Test("读到设置时不查余额：走进那一组才查")
    func nothingIsLookedUpBeforeAGroupIsOpened() async {
        let api = ScriptedSystemAPI(settings: [.value(groups())])
        let vm = make(api)

        await vm.load()

        #expect(api.balanceCalls.isEmpty)
    }

    @Test("走进有余额的组：查这一组的余额，查一次；退回再进来不重查")
    func openingABalanceGroupLooksUpItsBalance() async throws {
        let api = ScriptedSystemAPI(settings: [.value(groups())])
        let vm = make(api)
        await vm.load()
        let agent = try #require(vm.group(id: "agent"))

        agent.start()
        agent.start()

        #expect(await eventually { agent.balance?.view != nil })
        #expect(api.balanceCalls == ["agent"])
    }

    @Test("没有余额的组：不查余额")
    func aGroupWithoutBalanceAsksForNone() async throws {
        let api = ScriptedSystemAPI(settings: [.value(groups())])
        let vm = make(api)
        await vm.load()
        let backup = try #require(vm.group(id: "backup"))

        backup.start()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(backup.balance == nil)
        #expect(api.balanceCalls.isEmpty)
    }

    @Test("保存了这一组的 Key：余额重查；保存的不是密钥就不重查")
    func savingTheKeyLooksAgain() async throws {
        let newKey = setting(
            "agent.deepseek_api_key", label: "DeepSeek API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(
            settings: [.value(groups())], update: [.value(groups(apiKeyItem: newKey))])
        let vm = make(api)
        await vm.load()
        let agent = try #require(vm.group(id: "agent"))
        agent.start()
        #expect(await eventually { api.balanceCalls.count == 1 })
        agent.field(for: "agent.deepseek_api_key")?.draft = "FixtureSecret_new"

        await agent.save()

        #expect(await eventually { api.balanceCalls.count == 2 })
        #expect(api.balanceCalls == ["agent", "agent"])
    }

    @Test("保存的不是密钥：不重查")
    func savingSomethingThatIsNotAKeyDoesNotLookAgain() async throws {
        let api = ScriptedSystemAPI(
            settings: [.value(groups())], update: [.value(groups(modelItem: modelSaved))])
        let vm = make(api)
        await vm.load()
        let agent = try #require(vm.group(id: "agent"))
        agent.start()
        #expect(await eventually { api.balanceCalls.count == 1 })
        agent.field(for: "agent.deepseek_model")?.draft = "deepseek-reasoner"

        await agent.save()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(api.updateCalls.count == 1)
        #expect(api.balanceCalls == ["agent"])
    }

    @Test("用户还没走进的组，密钥变了也不去查：等走进去时再查")
    func aGroupNobodyHasOpenedIsNotQueriedWhenItsKeyChanges() async throws {
        let changed = setting(
            "agent.deepseek_api_key", label: "DeepSeek API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
            value: "FixtureSecret_ds_new", configured: true, updatedAt: savedAt, updatedBy: alice)
        let api = ScriptedSystemAPI(
            settings: [.value(groups())],
            update: [
                .value(
                    payload(
                        group("agent", balance: true, [changed, model]),
                        group("backup", title: "异地备份", [changed])))
            ])
        let vm = make(api)
        await vm.load()
        let backup = try #require(vm.group(id: "backup"))
        backup.start()
        #expect(await eventually { api.balanceCalls.isEmpty })
        backup.field(for: "backup.passphrase")?.draft = "FixtureSecret_x"

        await backup.save()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(api.balanceCalls.isEmpty)
        let agent = try #require(vm.group(id: "agent"))
        agent.start()
        #expect(await eventually { api.balanceCalls == ["agent"] })
    }
}
