import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolClash

/// clashContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func clashContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

// MARK: 样例数据（明显是假的；名字与 Web 的 `ClashView.test.ts` 同一份）

let hongKong = "🇭🇰 香港 01"
let tokyo = "🇯🇵 日本/东京 02"
let failover = "自动故障转移"
let picker = "手动/选择 1"

func sampleGroups() -> [ClashGroup] {
    [
        ClashGroup(
            name: failover, type: "Fallback", now: hongKong, fixed: "", selectable: true,
            nodes: [
                ClashNode(name: hongKong, type: "Vless", delay: 87), ClashNode(name: tokyo, type: "Vless", delay: 0),
            ]),
        ClashGroup(
            name: picker, type: "Selector", now: failover, fixed: "", selectable: true,
            nodes: [
                ClashNode(name: failover, type: "Fallback", delay: 87),
                ClashNode(name: hongKong, type: "Vless", delay: 87),
                ClashNode(name: "DIRECT", type: "Direct", delay: -1),
            ]),
        ClashGroup(
            name: "GLOBAL", type: "Selector", now: "DIRECT", fixed: "", selectable: true,
            nodes: [
                ClashNode(name: "DIRECT", type: "Direct", delay: -1),
                ClashNode(name: hongKong, type: "Vless", delay: 87),
            ]),
    ]
}

/// 内核里没有订阅源：升级之前的样子，页面上不该多出任何东西。
let noSubscription = ClashSubscription(
    configured: false, provider: false, nodes: 0, pending: false, updatedAt: "", intervalHours: 24, error: "",
    warning: "")

func sampleSubscription(
    configured: Bool = true, provider: Bool = true, nodes: Int = 12, pending: Bool = false,
    updatedAt: String = "2026-11-22T08:30:00Z", error: String = "", warning: String = ""
) -> ClashSubscription {
    ClashSubscription(
        configured: configured, provider: provider, nodes: nodes, pending: pending, updatedAt: updatedAt,
        intervalHours: 24, error: error, warning: warning)
}

func sampleTraffic(_ at: Int64, _ upload: Int64, _ download: Int64, connections: Int = 3) -> ClashTraffic {
    ClashTraffic(uploadTotal: upload, downloadTotal: download, connections: connections, at: at)
}

func onlineState(
    mode: String = "rule", controller: String = "http://127.0.0.1:9090", mixedPort: Int = 7890, httpPort: Int = 0,
    socksPort: Int = 0, traffic: ClashTraffic? = sampleTraffic(1_000_000, 1024, 5120),
    groups: [ClashGroup] = sampleGroups(), subscription: ClashSubscription = noSubscription
) -> ClashState {
    ClashState(
        online: true, problem: "", message: "", controller: controller, version: "v1.19.33", mode: mode,
        mixedPort: mixedPort, httpPort: httpPort, socksPort: socksPort, traffic: traffic, groups: groups,
        subscription: subscription)
}

func offlineState(problem: String, message: String) -> ClashState {
    ClashState(
        online: false, problem: problem, message: message, controller: "http://127.0.0.1:9090", version: "",
        mode: "", mixedPort: 0, httpPort: 0, socksPort: 0, traffic: nil, groups: [], subscription: noSubscription)
}

let networkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")

/// stateWith 在默认状态上改某个组此刻在用的节点，模拟「内核选定了这个节点」。
func stateWith(group name: String, now node: String, fixed: String = "") -> ClashState {
    onlineState(
        groups: sampleGroups().map { group in
            guard group.name == name else { return group }
            return ClashGroup(
                name: group.name, type: group.type, now: node, fixed: fixed, selectable: group.selectable,
                nodes: group.nodes)
        })
}

// MARK: 假接口

/// ScriptedClashAPI 是按剧本回答的假接口：六个调用各自能停在半路，也各自记下被调了几次、带什么参数。
@MainActor
final class ScriptedClashAPI: ClashAPI {
    /// states 依次回答「读状态」，用完后一直回最后一项。回答在请求发出的那一刻就定下，挂起不改变它。
    var states: [Result<ClashState, ApiError>]
    var modeFailure: ApiError?
    var selectFailure: ApiError?
    var unpinFailure: ApiError?
    var testResult: Result<ClashTestResult, ApiError> = .success(ClashTestResult(total: 2, alive: 1))
    var refreshResult: Result<ClashSubscriptionResult, ApiError> = .success(
        ClashSubscriptionResult(nodes: 15, updatedAt: "2026-11-22T09:30:00Z"))
    /// cancelledAs 不为空时，挂起的读取被取消后抛这个错误、而不是 `CancellationError`：
    /// 真实的网络层可能把「请求被取消」翻成自己的错误，页面不能把它当成刷新失败。
    var cancelledAs: ApiError?
    /// throwsCancellation 为真时读取直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false

    let holdState = Hold()
    let holdMode = Hold()
    let holdSelect = Hold()
    let holdUnpin = Hold()
    let holdTest = Hold()
    let holdRefresh = Hold()

    private(set) var stateCalls = 0
    private(set) var modeCalls: [ClashMode] = []
    private(set) var selectCalls: [SelectCall] = []
    private(set) var unpinCalls: [String] = []
    private(set) var testCalls: [String] = []
    private(set) var refreshCalls = 0

    struct SelectCall: Equatable {
        let group: String
        let node: String
    }

    init(states: [Result<ClashState, ApiError>] = [.success(onlineState())]) {
        self.states = states
    }

    func state() async throws -> ClashState {
        let scripted = states[min(stateCalls, states.count - 1)]
        stateCalls += 1
        if throwsCancellation { throw CancellationError() }
        if holdState.isOn {
            await holdState.wait()
            if Task.isCancelled, let cancelledAs { throw cancelledAs }
            try Task.checkCancellation()
        }
        return try scripted.get()
    }

    func setMode(_ mode: ClashMode) async throws {
        modeCalls.append(mode)
        let failure = modeFailure
        await holdMode.wait()
        if let failure { throw failure }
    }

    func select(group: String, node: String) async throws {
        selectCalls.append(SelectCall(group: group, node: node))
        let failure = selectFailure
        await holdSelect.wait()
        if let failure { throw failure }
    }

    func unpin(group: String) async throws {
        unpinCalls.append(group)
        let failure = unpinFailure
        await holdUnpin.wait()
        if let failure { throw failure }
    }

    func test(group: String) async throws -> ClashTestResult {
        testCalls.append(group)
        let scripted = testResult
        await holdTest.wait()
        return try scripted.get()
    }

    func refreshSubscription() async throws -> ClashSubscriptionResult {
        refreshCalls += 1
        let scripted = refreshResult
        await holdRefresh.wait()
        return try scripted.get()
    }
}
