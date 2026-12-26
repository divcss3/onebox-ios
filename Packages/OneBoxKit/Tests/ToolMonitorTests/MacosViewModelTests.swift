import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// macOS 虚拟机启停视图模型：确认、单飞、失败提示与成功提示，对应 Web 的 `MacosManager.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MacosViewModelTests {
    private func make(_ api: ScriptedWindowsAPI, toasts: ToastCenter) -> MacosViewModel {
        MacosViewModel(api: api, context: monitorContext(toasts: toasts))
    }

    @Test("没发请求时什么都没有")
    func idle() {
        let vm = make(ScriptedWindowsAPI(), toasts: ToastCenter())
        #expect(vm.sending == nil)
        #expect(vm.pending == nil)
    }

    @Test("选中只记在 pending，确认才发；成功收下返回 true 并弹提示")
    func confirmFlow() async {
        let api = ScriptedWindowsAPI()
        api.holdMacos.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        vm.choose(.stop)
        #expect(vm.pending == .stop)
        #expect(api.macosRequests.isEmpty)

        let sent = Task { await vm.confirm(.stop) }
        #expect(await eventually { api.holdMacos.count == 1 })
        #expect(vm.pending == nil)
        #expect(vm.sending == .stop)
        #expect(api.macosRequests == [.stop])

        api.holdMacos.isOn = false
        api.holdMacos.release()
        let accepted = await sent.value
        #expect(accepted)
        #expect(vm.sending == nil)
        #expect(toastMessages(toasts, .success) == [MacosPresentation.sent(.stop)])
        #expect(toastMessages(toasts, .error).isEmpty)
    }

    @Test("取消清除 pending，不发请求")
    func cancelClearsPending() {
        let api = ScriptedWindowsAPI()
        let vm = make(api, toasts: ToastCenter())
        vm.choose(.start)
        vm.cancelPending()
        #expect(vm.pending == nil)
        #expect(api.macosRequests.isEmpty)
    }

    @Test("发送中再选动作或被再请求都被忽略：同一刻只发一个")
    func singleFlight() async {
        let api = ScriptedWindowsAPI()
        api.holdMacos.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let first = Task { await vm.request(.start) }
        #expect(await eventually { api.holdMacos.count == 1 })

        vm.choose(.stop)
        #expect(vm.pending == nil)
        let second = await vm.request(.stop)
        #expect(!second)
        #expect(api.macosRequests == [.start])

        api.holdMacos.isOn = false
        api.holdMacos.release()
        let accepted = await first.value
        #expect(accepted)
        #expect(toastMessages(toasts, .success) == [MacosPresentation.sent(.start)])
    }

    @Test("每个动作都提示已发出", arguments: WindowsMacosAction.allCases)
    func successToast(action: WindowsMacosAction) async {
        let api = ScriptedWindowsAPI()
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let accepted = await vm.request(action)
        #expect(accepted)
        #expect(api.macosRequests == [action])
        #expect(toastMessages(toasts, .success) == [MacosPresentation.sent(action)])
        #expect(toastMessages(toasts, .error).isEmpty)
        #expect(vm.sending == nil)
    }

    @Test("被拒绝：弹服务器的原话并返回 false，不能同时说成功")
    func refusalShowsServerWords() async {
        let refusal = ApiError(status: 409, message: "Windows 不在线，无法管理 macOS")
        let api = ScriptedWindowsAPI()
        api.macosAnswer = { _ in .failure(refusal) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let accepted = await vm.request(.start)
        #expect(!accepted)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == [refusal.message])
        #expect(vm.sending == nil)
    }
}
