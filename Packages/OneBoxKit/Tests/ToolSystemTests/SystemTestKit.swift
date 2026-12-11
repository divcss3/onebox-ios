import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// systemContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func systemContext(
    api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter(), tools: [ToolMeta] = []
) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: tools, toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

let networkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")

// MARK: 样例数据（明显是假的；名字与 Web 的 `SettingField.test.ts`、`SystemView.test.ts` 同一份）

let savedAt = "2026-11-21T10:00:00Z"
let alice = "alice@example.test"
let secretValue = "FixtureSecret_1234567890abcdef"

func setting(
    _ key: String, label: String = "模型", description: String = "工具调用 DeepSeek 时默认使用的模型名称。",
    kind: SettingKind = .text, value: String = "", defaultValue: String = "", optionsFrom: String = "",
    configured: Bool = false, updatedAt: String = "", updatedBy: String = ""
) -> SettingItem {
    SettingItem(
        key: key, label: label, description: description, kind: kind, value: value, defaultValue: defaultValue,
        optionsFrom: optionsFrom, configured: configured, updatedAt: updatedAt, updatedBy: updatedBy)
}

/// model 是有默认值的文本设置，没保存过。
let model = setting("deepseek.model", value: "deepseek-chat", defaultValue: "deepseek-chat")
/// modelSaved 是同一项保存过别的值。
let modelSaved = setting(
    "deepseek.model", value: "deepseek-reasoner", defaultValue: "deepseek-chat", configured: true,
    updatedAt: savedAt, updatedBy: alice)
/// apiKey 是没设过的密钥。
let apiKey = setting(
    "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret)
let apiKeySet = setting(
    "deepseek.api_key", label: "API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
    value: secretValue, configured: true, updatedAt: savedAt, updatedBy: alice)
/// choice 是从候选项里选的设置，没有默认值。
let choice = setting(
    "openrouter.model", description: "「Agent」页用 OpenRouter 时使用的模型。", optionsFrom: "openrouter-models")
let choiceSaved = setting(
    "openrouter.model", description: "「Agent」页用 OpenRouter 时使用的模型。", value: "acme/foo:free",
    optionsFrom: "openrouter-models", configured: true, updatedAt: savedAt, updatedBy: alice)

func group(
    _ id: String, title: String = "DeepSeek", description: String = "让各个工具调用 DeepSeek 的大模型接口。",
    balance: Bool = false, test: Bool = false, _ settings: [SettingItem]
) -> SettingGroup {
    SettingGroup(id: id, title: title, description: description, balance: balance, test: test, settings: settings)
}

func payload(_ groups: SettingGroup...) -> SettingsPayload { SettingsPayload(groups: groups) }

/// payloadOf 是只有 DeepSeek 一组的设置全貌。
func payloadOf(_ settings: SettingItem...) -> SettingsPayload { payload(group("deepseek", settings)) }

let checkedAt = "2026-11-23T10:30:00Z"

let ranking = OptionsPayload(
    state: .ok,
    options: [
        OptionChoice(value: "acme/foo:free", label: "Acme: Foo (free)"),
        OptionChoice(value: "acme/bar", label: "Acme: Bar"),
    ], message: "", checkedAt: checkedAt)

func options(_ choices: [OptionChoice], state: LookupState = .ok, message: String = "") -> OptionsPayload {
    OptionsPayload(state: state, options: choices, message: message, checkedAt: checkedAt)
}

let deepseekBalance = BalancePayload(
    state: .ok,
    items: [
        BalanceEntry(label: "总余额", value: "¥12.34"), BalanceEntry(label: "充值", value: "¥10.00"),
        BalanceEntry(label: "赠送", value: "¥2.34"),
    ], message: "", checkedAt: checkedAt)

func balance(_ values: [String], state: LookupState = .ok, message: String = "") -> BalancePayload {
    BalancePayload(
        state: state, items: values.map { BalanceEntry(label: "总余额", value: $0) }, message: message,
        checkedAt: checkedAt)
}

// MARK: 成员的样例数据（名字与 Web 的 `MembersPanel.test.ts`、`MemberDialog.test.ts` 同一份）

/// registry 是这个 App 认得的应用：系统管理是超管专用的，不在可授权的里面；注册表顺序决定名字的顺序。
let registry: [ToolMeta] = [
    ToolMeta(id: "files", title: "文件", requiresAuth: true, superOnly: false, landing: false),
    ToolMeta(id: "system", title: "系统管理", requiresAuth: true, superOnly: true, landing: false),
    ToolMeta(id: "clash", title: "Clash", requiresAuth: true, superOnly: false, landing: false),
    ToolMeta(id: "fund", title: "基金", requiresAuth: true, superOnly: false, landing: false),
]

let wife = Member(id: 7, email: "wife@example.test", apps: ["clash", "fund"], createdAt: "2026-12-06T10:00:00Z")
let kid = Member(id: 9, email: "kid@example.test", apps: [], createdAt: "2026-12-06T11:00:00Z")

/// nobody 是还没有成员的名单；服务器还说 `vnstat` 能授权，可这个 App 没有它的页面。
let nobody = MembersPayload(superEmail: "me@example.test", members: [], apps: ["files", "fund", "clash", "vnstat"])
let two = MembersPayload(superEmail: "me@example.test", members: [wife, kid], apps: nobody.apps)

func membersPayload(_ members: Member...) -> MembersPayload {
    MembersPayload(superEmail: "me@example.test", members: members, apps: nobody.apps)
}

/// appChoices 是 Web 里勾选框的顺序：文件、Clash、基金（注册表的顺序，不是服务器给的）。
let appChoices = [
    AssignableApp(id: "files", title: "文件"), AssignableApp(id: "clash", title: "Clash"),
    AssignableApp(id: "fund", title: "基金"),
]

// MARK: 假接口

/// Script 是一个接口调用的剧本：每次调用按顺序取一步，用完后一直重复最后一步。
/// `hold` 让这次调用停在半路，直到测试用 `release` 放行：这样才能在「请求在途」的时候做别的事，
/// 验证晚到的旧答案不会盖掉新的、同一刻连点只发一个请求。
@MainActor
final class Script<Value: Sendable> {
    enum Step {
        case value(Value)
        case failure(any Error)
        case hold
    }

    private let steps: [Step]
    private var held: [CheckedContinuation<Value, any Error>] = []
    private(set) var calls = 0

    init(_ steps: [Step]) { self.steps = steps }

    /// heldCount 是现在停在半路的调用数。
    var heldCount: Int { held.count }

    func next() async throws -> Value {
        let step = steps[min(calls, steps.count - 1)]
        calls += 1
        switch step {
        case .value(let value): return value
        case .failure(let error): throw error
        case .hold: return try await withCheckedThrowingContinuation { held.append($0) }
        }
    }

    /// release 放行第 `index` 个停在半路的调用（按到达的先后），给它一个结果。
    func release(_ index: Int = 0, with result: Result<Value, any Error>) {
        held[index].resume(with: result)
    }
}

/// ScriptedSystemAPI 是按剧本回答的假接口：五个调用各有一份剧本，也各自记下被调了几次、带什么参数。
@MainActor
final class ScriptedSystemAPI: SystemAPI {
    let settingsScript: Script<SettingsPayload>
    let updateScript: Script<SettingsPayload>
    let optionsScript: Script<OptionsPayload>
    let balanceScript: Script<BalancePayload>
    let testScript: Script<TestPayload>
    let membersScript: Script<MembersPayload>
    let addMemberScript: Script<MembersPayload>
    let setMemberAppsScript: Script<MembersPayload>
    let removeMemberScript: Script<MembersPayload>

    private(set) var updateCalls: [SettingsChange] = []
    private(set) var optionsCalls: [String] = []
    private(set) var balanceCalls: [String] = []
    private(set) var testCalls: [String] = []
    private(set) var addMemberCalls: [AddMemberCall] = []
    private(set) var setMemberAppsCalls: [SetMemberAppsCall] = []
    private(set) var removeMemberCalls: [Int] = []

    struct AddMemberCall: Equatable {
        let email: String
        let apps: [String]
    }

    struct SetMemberAppsCall: Equatable {
        let id: Int
        let apps: [String]
    }

    init(
        settings: [Script<SettingsPayload>.Step] = [.value(SettingsPayload(groups: []))],
        update: [Script<SettingsPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给更新准备剧本"))],
        options: [Script<OptionsPayload>.Step] = [.value(ranking)],
        balance: [Script<BalancePayload>.Step] = [.value(deepseekBalance)],
        test: [Script<TestPayload>.Step] = [
            .value(TestPayload(state: .ok, message: "已发送，请看看手机上收到了没有。", checkedAt: checkedAt))
        ],
        members: [Script<MembersPayload>.Step] = [.value(two)],
        addMember: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给添加准备剧本"))],
        setMemberApps: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给改授权准备剧本"))],
        removeMember: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给删除准备剧本"))]
    ) {
        settingsScript = Script(settings)
        updateScript = Script(update)
        optionsScript = Script(options)
        balanceScript = Script(balance)
        testScript = Script(test)
        membersScript = Script(members)
        addMemberScript = Script(addMember)
        setMemberAppsScript = Script(setMemberApps)
        removeMemberScript = Script(removeMember)
    }

    var settingsCalls: Int { settingsScript.calls }

    func settings() async throws -> SettingsPayload {
        try await settingsScript.next()
    }

    func update(_ change: SettingsChange) async throws -> SettingsPayload {
        updateCalls.append(change)
        return try await updateScript.next()
    }

    func options(_ name: String) async throws -> OptionsPayload {
        optionsCalls.append(name)
        return try await optionsScript.next()
    }

    func balance(group: String) async throws -> BalancePayload {
        balanceCalls.append(group)
        return try await balanceScript.next()
    }

    func test(group: String) async throws -> TestPayload {
        testCalls.append(group)
        return try await testScript.next()
    }

    var membersCalls: Int { membersScript.calls }

    func members() async throws -> MembersPayload {
        try await membersScript.next()
    }

    func addMember(email: String, apps: [String]) async throws -> MembersPayload {
        addMemberCalls.append(AddMemberCall(email: email, apps: apps))
        return try await addMemberScript.next()
    }

    func setMemberApps(id: Int, apps: [String]) async throws -> MembersPayload {
        setMemberAppsCalls.append(SetMemberAppsCall(id: id, apps: apps))
        return try await setMemberAppsScript.next()
    }

    func removeMember(id: Int) async throws -> MembersPayload {
        removeMemberCalls.append(id)
        return try await removeMemberScript.next()
    }
}
