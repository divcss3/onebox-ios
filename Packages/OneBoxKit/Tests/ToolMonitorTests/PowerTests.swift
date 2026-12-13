import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

// 重启与关机：接口、解码、文案与视图模型，逐条对应 Web 的 `PowerButtons.test.ts`。
// 绝不碰真实服务器：接口是假的，传输层是桩，夹具是静态回放。

/// monitorContext 造一份工具上下文；提示收在 `toasts` 里，测试读它。
@MainActor
func monitorContext(toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: APIHarness().api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

/// ScriptedPowerAPI 是按剧本回答的电源假接口：能停在半路，并记下每次请求的动作。
@MainActor
final class ScriptedPowerAPI: PowerAPI {
    /// answer 决定回什么，默认是收下（回 `{action}`）。回答在请求发出的那一刻就定下，挂起不改变它。
    var answer: (PowerAction) -> Result<PowerRequested, ApiError> = { .success(PowerRequested(action: $0)) }
    /// throwsCancellation 为真时直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false
    let hold = Hold()

    private(set) var requests: [PowerAction] = []

    func requestPower(_ action: PowerAction) async throws -> PowerRequested {
        requests.append(action)
        let result = answer(action)
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

/// 后端 `power.go` 里被拒绝时的两句原话。
private let helperMissing = ApiError(status: 409, message: "服务器上还没有装好重启与关机的辅助服务，安装方法见 docs/server-monitor.md")
private let stillPending = ApiError(status: 409, message: "上一个请求还在处理，请稍候")

// MARK: 接口与解码

struct PowerAPITests {
    @Test("重启与关机走 POST /api/monitor/power，请求体是 {action}", arguments: PowerAction.allCases)
    func requestsThePower(action: PowerAction) async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/monitor/power", .ok(.object(["action": .string(action.rawValue)])))
        let reply = try await LiveMonitorAPI(client: h.api).requestPower(action)
        #expect(reply == PowerRequested(action: action))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/monitor/power")
        let body = try #require(sent.body)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["action": action.rawValue])
    }

    @Test("被拒绝时抛服务器的原话，由界面弹出")
    func refusalCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/monitor/power", .apiFailure(status: helperMissing.status, message: helperMissing.message))
        do {
            _ = try await LiveMonitorAPI(client: h.api).requestPower(.reboot)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == helperMissing.message)
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}

struct PowerDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    @Test("夹具里的回复解出动作", arguments: PowerAction.allCases)
    func decodesTheReply(action: PowerAction) throws {
        let reply = try Fixture.decode(Envelope<PowerRequested>.self, from: "monitor/power-\(action.rawValue).json")
            .data
        #expect(reply == PowerRequested(action: action))
    }

    @Test("不认识的动作解不出来：不替服务器编一个")
    func anUnknownActionDoesNotDecode() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PowerRequested.self, from: Data(#"{"action":"hibernate"}"#.utf8))
        }
    }
}

// MARK: 文案

struct PowerPresentationTests {
    @Test("菜单项与弹窗确认键上的字，逐字取自 Web；弹窗标题是 iOS 独有的")
    func words() {
        #expect(PowerPresentation.label(.reboot) == "重启")
        #expect(PowerPresentation.label(.poweroff) == "关机")
        #expect(PowerPresentation.confirmAlertTitle(.reboot) == "重启服务器？")
        #expect(PowerPresentation.confirmAlertTitle(.poweroff) == "关机？")
    }

    @Test("发出后的提示只说「已发出」：执行与否服务器自己也不知道")
    func sentNotices() {
        #expect(PowerPresentation.sent(.reboot) == "已发出重启请求，服务器马上开始重启，页面会在它回来后自动恢复")
        #expect(PowerPresentation.sent(.poweroff) == "已发出关机请求，服务器马上关机；要再开机，得有人到机器旁按电源键")
    }
}

// MARK: 视图模型

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PowerViewModelTests {
    private func make(_ api: ScriptedPowerAPI, toasts: ToastCenter) -> PowerViewModel {
        PowerViewModel(api: api, context: monitorContext(toasts: toasts))
    }

    @Test("没发请求时什么都没有")
    func idle() {
        let vm = make(ScriptedPowerAPI(), toasts: ToastCenter())
        #expect(vm.sending == nil)
        #expect(vm.pending == nil)
    }

    @Test("菜单选中只记在 pending，确认才发，取消不发")
    func confirmFlow() async {
        let api = ScriptedPowerAPI()
        api.hold.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        vm.choose(.reboot)
        #expect(vm.pending == .reboot)
        #expect(api.requests.isEmpty)

        let sent = Task { await vm.confirm(.reboot) }
        #expect(await eventually { api.hold.count == 1 })
        #expect(vm.pending == nil)
        #expect(api.requests == [.reboot])

        api.hold.isOn = false
        api.hold.release()
        await sent.value
        #expect(toastMessages(toasts, .success) == [PowerPresentation.sent(.reboot)])
    }

    @Test("取消清除 pending，不会发请求")
    func cancelClearsPending() {
        let api = ScriptedPowerAPI()
        let vm = make(api, toasts: ToastCenter())
        vm.choose(.poweroff)
        vm.cancelPending()
        #expect(vm.pending == nil)
        #expect(api.requests.isEmpty)
    }

    @Test("发送中再选动作被忽略：弹窗里不会排上第二个")
    func choosingWhileSendingIsIgnored() async {
        let api = ScriptedPowerAPI()
        api.hold.isOn = true
        let vm = make(api, toasts: ToastCenter())
        let first = Task { await vm.request(.reboot) }
        #expect(await eventually { api.hold.count == 1 })

        vm.choose(.poweroff)
        #expect(vm.pending == nil)

        api.hold.isOn = false
        api.hold.release()
        await first.value
        #expect(api.requests == [.reboot])
    }

    @Test("重启：请求发出去，收下之后提示已发出", arguments: PowerAction.allCases)
    func requestsAndAnnounces(action: PowerAction) async {
        let api = ScriptedPowerAPI()
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.request(action)
        #expect(api.requests == [action])
        #expect(toastMessages(toasts, .success) == [PowerPresentation.sent(action)])
        #expect(toastMessages(toasts, .error).isEmpty)
        #expect(vm.sending == nil)
    }

    @Test("被拒绝：弹服务器的原话，不能同时说成功", arguments: [helperMissing, stillPending])
    func refusedShowsTheServersWords(refusal: ApiError) async {
        let api = ScriptedPowerAPI()
        api.answer = { _ in .failure(refusal) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.request(.poweroff)
        #expect(toastMessages(toasts, .error) == [refusal.message])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.sending == nil)
    }

    @Test("发送中同一刻只发一个：别的点击被忽略，发完才能再发")
    func onlyOneAtATime() async {
        let api = ScriptedPowerAPI()
        api.hold.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let first = Task { await vm.request(.reboot) }
        #expect(await eventually { api.hold.count == 1 })
        #expect(vm.sending == .reboot)

        await vm.request(.poweroff)
        await vm.request(.reboot)
        #expect(api.requests == [.reboot])

        api.hold.isOn = false
        api.hold.release()
        await first.value
        #expect(vm.sending == nil)
        #expect(toastMessages(toasts, .success) == [PowerPresentation.sent(.reboot)])
    }

    @Test("失败之后可以再发，不会卡在发送中")
    func canRetryAfterARefusal() async {
        let api = ScriptedPowerAPI()
        api.answer = { _ in .failure(stillPending) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.request(.reboot)
        #expect(vm.sending == nil)

        api.answer = { .success(PowerRequested(action: $0)) }
        await vm.request(.reboot)
        #expect(api.requests == [.reboot, .reboot])
        #expect(toastMessages(toasts, .success) == [PowerPresentation.sent(.reboot)])
        #expect(toastMessages(toasts, .error) == [stillPending.message])
    }

    @Test("请求被取消（离开页面时）不是失败，也没有成功：什么提示都不弹")
    func cancellationSaysNothing() async {
        let api = ScriptedPowerAPI()
        api.throwsCancellation = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.request(.reboot)
        #expect(toasts.toasts.isEmpty)
        #expect(vm.sending == nil)
    }
}
