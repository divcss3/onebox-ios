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
    _ key: String, label: String = "DeepSeek 模型", description: String = "工具调用 DeepSeek 时默认使用的模型名称。",
    kind: SettingKind = .text, value: String = "", defaultValue: String = "",
    configured: Bool = false, updatedAt: String = "", updatedBy: String = ""
) -> SettingItem {
    SettingItem(
        key: key, label: label, description: description, kind: kind, value: value, defaultValue: defaultValue,
        configured: configured, updatedAt: updatedAt, updatedBy: updatedBy)
}

/// model 是有默认值的文本设置，没保存过。
let model = setting("agent.deepseek_model", value: "deepseek-chat", defaultValue: "deepseek-chat")
/// modelSaved 是同一项保存过别的值。
let modelSaved = setting(
    "agent.deepseek_model", value: "deepseek-reasoner", defaultValue: "deepseek-chat", configured: true,
    updatedAt: savedAt, updatedBy: alice)
/// apiKey 是没设过的密钥。
let apiKey = setting(
    "agent.deepseek_api_key", label: "DeepSeek API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret)
let apiKeySet = setting(
    "agent.deepseek_api_key", label: "DeepSeek API Key", description: "在 DeepSeek 开放平台创建。", kind: .secret,
    value: secretValue, configured: true, updatedAt: savedAt, updatedBy: alice)

func group(
    _ id: String, title: String = "Agent", description: String = "「Agent」背后的 Codex 服务与 DeepSeek API。",
    balance: Bool = false, test: Bool = false, _ settings: [SettingItem]
) -> SettingGroup {
    SettingGroup(id: id, title: title, description: description, balance: balance, test: test, settings: settings)
}

func payload(_ groups: SettingGroup...) -> SettingsPayload { SettingsPayload(groups: groups) }

/// payloadOf 是只有 Agent 一组的设置全貌。
func payloadOf(_ settings: SettingItem...) -> SettingsPayload { payload(group("agent", settings)) }

let checkedAt = "2026-11-23T10:30:00Z"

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

/// nobody 是还没有成员的名单；服务器还说 `meter` 能授权，可这个 App 没有它的页面。
let nobody = MembersPayload(superEmail: "me@example.test", members: [], apps: ["files", "fund", "clash", "meter"])
let two = MembersPayload(superEmail: "me@example.test", members: [wife, kid], apps: nobody.apps)

func membersPayload(_ members: Member...) -> MembersPayload {
    MembersPayload(superEmail: "me@example.test", members: members, apps: nobody.apps)
}

/// appChoices 是 Web 里勾选框的顺序：文件、Clash、基金（注册表的顺序，不是服务器给的）。
let appChoices = [
    AssignableApp(id: "files", title: "文件"), AssignableApp(id: "clash", title: "Clash"),
    AssignableApp(id: "fund", title: "基金"),
]

// MARK: VPS 线路的样例数据

let vpsJapan = VpsNode(
    id: 1, name: "日本", ip: "142.248.137.70", proxyURL: "socks5://127.0.0.1:1080",
    createdAt: "2026-12-31T00:00:00Z", updatedAt: "2026-12-31T00:00:00Z")
let vpsKorea = VpsNode(
    id: 2, name: "韩国", ip: "43.155.211.71", proxyURL: "socks5://127.0.0.1:1081",
    createdAt: "2026-12-31T00:00:00Z", updatedAt: "2026-12-31T00:00:00Z")
let emptyVps = VpsPayload(
    nodes: [], ingressNodeID: nil, egressNodeID: nil, egressProxySet: false, domain: "divcss3.bid")
let defaultVps = VpsPayload(
    nodes: [vpsJapan, vpsKorea], ingressNodeID: 1, egressNodeID: nil, egressProxySet: false,
    domain: "divcss3.bid")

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

/// ScriptedSystemAPI 是按剧本回答的假接口：各调用各有一份剧本，也各自记下被调了几次、带什么参数。
@MainActor
final class ScriptedSystemAPI: SystemAPI {
    let settingsScript: Script<SettingsPayload>
    let updateScript: Script<SettingsPayload>
    let balanceScript: Script<BalancePayload>
    let testScript: Script<TestPayload>
    let membersScript: Script<MembersPayload>
    let addMemberScript: Script<MembersPayload>
    let setMemberAppsScript: Script<MembersPayload>
    let removeMemberScript: Script<MembersPayload>
    let logsScript: Script<SystemLogsPayload>
    let vpsScript: Script<VpsPayload>
    let addVpsNodeScript: Script<VpsPayload>
    let updateVpsNodeScript: Script<VpsPayload>
    let removeVpsNodeScript: Script<VpsPayload>
    let switchVpsIngressScript: Script<VpsPayload>
    let switchVpsEgressScript: Script<VpsPayload>

    private(set) var updateCalls: [SettingsChange] = []
    private(set) var balanceCalls: [String] = []
    private(set) var testCalls: [String] = []
    private(set) var addMemberCalls: [AddMemberCall] = []
    private(set) var setMemberAppsCalls: [SetMemberAppsCall] = []
    private(set) var removeMemberCalls: [Int] = []
    private(set) var logsCalls: [SystemLogsQuery] = []
    private(set) var addVpsNodeCalls: [VpsNodeInput] = []
    private(set) var updateVpsNodeCalls: [(Int, VpsNodeInput)] = []
    private(set) var removeVpsNodeCalls: [Int] = []
    private(set) var switchVpsIngressCalls: [Int] = []
    private(set) var switchVpsEgressCalls: [Int] = []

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
        balance: [Script<BalancePayload>.Step] = [.value(deepseekBalance)],
        test: [Script<TestPayload>.Step] = [
            .value(TestPayload(state: .ok, message: "已发送，请看看手机上收到了没有。", checkedAt: checkedAt))
        ],
        members: [Script<MembersPayload>.Step] = [.value(two)],
        addMember: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给添加准备剧本"))],
        setMemberApps: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给改授权准备剧本"))],
        removeMember: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给删除准备剧本"))],
        logs: [Script<SystemLogsPayload>.Step] = [.value(emptyLogs)],
        vps: [Script<VpsPayload>.Step] = [.value(defaultVps)],
        addVpsNode: [Script<VpsPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给添加线路准备剧本"))],
        updateVpsNode: [Script<VpsPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给保存线路准备剧本"))],
        removeVpsNode: [Script<VpsPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给删除线路准备剧本"))],
        switchVpsIngress: [Script<VpsPayload>.Step] = [.value(defaultVps)],
        switchVpsEgress: [Script<VpsPayload>.Step] = [.value(defaultVps)]
    ) {
        settingsScript = Script(settings)
        updateScript = Script(update)
        balanceScript = Script(balance)
        testScript = Script(test)
        membersScript = Script(members)
        addMemberScript = Script(addMember)
        setMemberAppsScript = Script(setMemberApps)
        removeMemberScript = Script(removeMember)
        logsScript = Script(logs)
        vpsScript = Script(vps)
        addVpsNodeScript = Script(addVpsNode)
        updateVpsNodeScript = Script(updateVpsNode)
        removeVpsNodeScript = Script(removeVpsNode)
        switchVpsIngressScript = Script(switchVpsIngress)
        switchVpsEgressScript = Script(switchVpsEgress)
    }

    var settingsCalls: Int { settingsScript.calls }

    func settings() async throws -> SettingsPayload {
        try await settingsScript.next()
    }

    func update(_ change: SettingsChange) async throws -> SettingsPayload {
        updateCalls.append(change)
        return try await updateScript.next()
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

    func logs(_ query: SystemLogsQuery) async throws -> SystemLogsPayload {
        logsCalls.append(query)
        return try await logsScript.next()
    }

    func vps() async throws -> VpsPayload {
        try await vpsScript.next()
    }

    func addVpsNode(_ input: VpsNodeInput) async throws -> VpsPayload {
        addVpsNodeCalls.append(input)
        return try await addVpsNodeScript.next()
    }

    func updateVpsNode(id: Int, _ input: VpsNodeInput) async throws -> VpsPayload {
        updateVpsNodeCalls.append((id, input))
        return try await updateVpsNodeScript.next()
    }

    func removeVpsNode(id: Int) async throws -> VpsPayload {
        removeVpsNodeCalls.append(id)
        return try await removeVpsNodeScript.next()
    }

    func switchVpsIngress(nodeID: Int) async throws -> VpsPayload {
        switchVpsIngressCalls.append(nodeID)
        return try await switchVpsIngressScript.next()
    }

    func switchVpsEgress(nodeID: Int) async throws -> VpsPayload {
        switchVpsEgressCalls.append(nodeID)
        return try await switchVpsEgressScript.next()
    }
}

// MARK: 日志的样例数据

let logsCheckedAt = "2026-12-22T08:00:00Z"

let emptyLogs = SystemLogsPayload(
    unit: .onebox, range: .h1, lines: SystemLogs.defaultLines, keyword: "", level: .all, entries: [],
    truncated: false, checkedAt: logsCheckedAt)

func logEntry(
    _ time: String, unit: String = "onebox", level: SystemLogsEntryLevel = .info, message: String
) -> SystemLogEntry {
    SystemLogEntry(time: time, unit: unit, level: level, message: message)
}

func logsPayload(
    _ entries: [SystemLogEntry], unit: SystemLogsUnit = .onebox, range: SystemLogsRange = .h1,
    keyword: String = "", level: SystemLogsLevel = .all, truncated: Bool = false
) -> SystemLogsPayload {
    SystemLogsPayload(
        unit: unit, range: range, lines: SystemLogs.defaultLines, keyword: keyword, level: level, entries: entries,
        truncated: truncated, checkedAt: logsCheckedAt)
}
