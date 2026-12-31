import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct VpsViewModelTests {
    private func make(_ api: ScriptedSystemAPI, toasts: ToastCenter = ToastCenter()) -> VpsViewModel {
        VpsViewModel(context: systemContext(toasts: toasts), api: api)
    }

    @Test("读到线路后默认选中当前入口与第一条可用线路")
    func loadsTheSeededNodes() async {
        let api = ScriptedSystemAPI(vps: [.value(defaultVps)])
        let model = make(api)

        await model.load()

        #expect(model.nodes.map(\.name) == ["日本", "韩国"])
        #expect(model.ingressChoice == 1)
        #expect(model.egressChoice == 1)
        #expect(model.ingressCurrent == "日本")
        #expect(model.egressCurrent == "未设置")
        #expect(model.isIngress(vpsJapan))
        #expect(!model.isEgress(vpsJapan))
    }

    @Test("手工改过出口代理时显示自定义")
    func showsCustomEgress() async {
        let api = ScriptedSystemAPI(vps: [
            .value(
                VpsPayload(
                    nodes: [vpsJapan, vpsKorea], ingressNodeID: nil, egressNodeID: nil, egressProxySet: true,
                    domain: "divcss3.bid"))
        ])
        let model = make(api)

        await model.load()

        #expect(model.egressCurrent == "自定义")
        #expect(model.ingressCurrent == SystemMessages.vpsNoIngressRecord)
    }

    @Test("外网入口与币安出口各自选择，互不影响")
    func switchesIngressAndEgressIndependently() async {
        let afterIngress = VpsPayload(
            nodes: [vpsJapan, vpsKorea], ingressNodeID: 2, egressNodeID: nil, egressProxySet: false,
            domain: "divcss3.bid")
        let afterEgress = VpsPayload(
            nodes: [vpsJapan, vpsKorea], ingressNodeID: 2, egressNodeID: 1, egressProxySet: true,
            domain: "divcss3.bid")
        let api = ScriptedSystemAPI(
            vps: [.value(defaultVps)], switchVpsIngress: [.value(afterIngress)], switchVpsEgress: [.value(afterEgress)])
        let toasts = ToastCenter()
        let model = make(api, toasts: toasts)
        await model.load()

        model.ingressChoice = 2
        await model.switchIngress()
        #expect(api.switchVpsIngressCalls == [2])
        #expect(model.ingressCurrent == "韩国")
        #expect(model.egressCurrent == "未设置")

        model.egressChoice = 1
        await model.switchEgress()
        #expect(api.switchVpsEgressCalls == [1])
        #expect(model.egressCurrent == "日本")
        #expect(model.ingressCurrent == "韩国")
        #expect(toastMessages(toasts, .success).contains(SystemMessages.vpsIngressSwitched))
        #expect(toastMessages(toasts, .success).contains(SystemMessages.vpsEgressSwitched))
    }

    @Test("切换失败时保留旧选择并把服务器原因写在对应卡片里")
    func switchFailureKeepsTheOldState() async {
        let api = ScriptedSystemAPI(
            vps: [.value(defaultVps)],
            switchVpsIngress: [.failure(ApiError(status: 502, message: "所选 VPS 还没有连通家里（连接失败或超时）"))])
        let model = make(api)
        await model.load()

        model.ingressChoice = 2
        await model.switchIngress()

        #expect(model.ingressCurrent == "日本")
        #expect(model.ingressFailure.contains("没有连通家里"))
        #expect(model.switching == nil)
    }

    @Test("新增、编辑与确认删除线路")
    func addsEditsAndDeletesNodes() async {
        let addedNode = VpsNode(
            id: 3, name: "新加坡", ip: "203.0.113.10", proxyURL: "socks5://127.0.0.1:1082",
            createdAt: "2026-12-31T01:00:00Z", updatedAt: "2026-12-31T01:00:00Z")
        let withAdded = VpsPayload(
            nodes: [vpsJapan, vpsKorea, addedNode], ingressNodeID: 1, egressNodeID: nil, egressProxySet: false,
            domain: "divcss3.bid")
        let afterUpdate = VpsPayload(
            nodes: [
                vpsJapan,
                VpsNode(
                    id: 2, name: "韩国 2", ip: "43.155.211.71", proxyURL: "socks5://127.0.0.1:1081",
                    createdAt: "2026-12-31T00:00:00Z", updatedAt: "2026-12-31T02:00:00Z"),
            ],
            ingressNodeID: 1, egressNodeID: nil, egressProxySet: false, domain: "divcss3.bid")
        let afterDelete = VpsPayload(
            nodes: [vpsJapan, vpsKorea], ingressNodeID: 1, egressNodeID: nil, egressProxySet: false,
            domain: "divcss3.bid")
        let api = ScriptedSystemAPI(
            vps: [.value(defaultVps)], addVpsNode: [.value(withAdded)], updateVpsNode: [.value(afterUpdate)],
            removeVpsNode: [.value(afterDelete)])
        let model = make(api)
        await model.load()

        model.beginAdd()
        model.name = "新加坡"
        model.ip = "203.0.113.10"
        model.proxyURL = "socks5://127.0.0.1:1082"
        await model.saveNode()
        #expect(
            api.addVpsNodeCalls == [VpsNodeInput(name: "新加坡", ip: "203.0.113.10", proxyURL: "socks5://127.0.0.1:1082")])
        #expect(model.nodes.map(\.name) == ["日本", "韩国", "新加坡"])
        #expect(!model.formOpen)

        model.beginEdit(vpsKorea)
        model.name = "韩国 2"
        await model.saveNode()
        #expect(api.updateVpsNodeCalls.count == 1)
        #expect(model.nodes[1].name == "韩国 2")

        await model.askOrDelete(vpsKorea)
        #expect(model.confirmingDeleteID == 2)
        #expect(api.removeVpsNodeCalls.isEmpty)
        await model.askOrDelete(vpsKorea)
        #expect(api.removeVpsNodeCalls == [2])
        #expect(model.nodes.count == 2)
    }

    @Test("删除被服务器拒绝时把原因写在列表上方")
    func deleteFailureIsShownInTheList() async {
        let api = ScriptedSystemAPI(
            vps: [.value(defaultVps)],
            removeVpsNode: [.failure(ApiError(status: 400, message: "这条线路正在作为外网入口，先切到别的线路再删除"))])
        let model = make(api)
        await model.load()

        await model.askOrDelete(vpsJapan)
        await model.askOrDelete(vpsJapan)

        #expect(model.listFailure.contains("外网入口"))
        #expect(model.nodes.count == 2)
    }

    @Test("读取失败后重试可以回到线路列表")
    func retryAfterLoadFailure() async {
        let api = ScriptedSystemAPI(vps: [.failure(networkDown), .value(defaultVps)])
        let model = make(api)

        await model.load()
        #expect(model.state.failureMessage == "网络连接失败，请检查网络后重试")
        await model.load()
        #expect(model.nodes.count == 2)
    }
}
