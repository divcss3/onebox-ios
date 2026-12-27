import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolV2ex

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exTabsEditorModelTests {
    private func make(
        _ api: ScriptedV2exAPI, tabs: [V2exTab] = V2exTab.defaultTabs, toasts: ToastCenter = ToastCenter()
    ) -> V2exTabsEditorModel {
        V2exTabsEditorModel(
            context: v2exContext(toasts: toasts), tabs: tabs, homeOptions: sampleHomeOptions(), api: api)
    }

    @Test("打开时复制当前标签，可添加首页板块与节点，重复的不能加；上移下移与移除有边界")
    func draftEditing() async {
        let api = ScriptedV2exAPI()
        let model = make(api)
        #expect(model.draft == V2exTab.defaultTabs)
        #expect(model.canAddMore)
        #expect(!model.saveDisabled)

        model.addHome(V2exTab(kind: .home, target: "tech", title: "技术"))
        model.addHome(V2exTab(kind: .home, target: "TECH", title: "重复的技术"))
        #expect(model.draft.map(\.target) == ["hot", "qna", "tech"])
        #expect(model.hasTab(kind: .home, target: "TECH"))

        model.addNode(NodeOption(name: "Share", title: "分享发现"))
        model.addNode(NodeOption(name: "share", title: "重复"))
        model.addNode(NodeOption(name: "python", title: ""))
        #expect(model.draft.map(\.tabID) == ["hot", "qna", "tech", "node:share", "node:python"])
        #expect(model.draft.last?.title == "python")

        model.move(index: 1, delta: -1)
        #expect(model.draft.map(\.tabID) == ["qna", "hot", "tech", "node:share", "node:python"])
        model.move(index: 0, delta: -1)
        #expect(model.draft.map(\.tabID) == ["qna", "hot", "tech", "node:share", "node:python"])
        model.move(index: 4, delta: 1)
        #expect(model.draft.map(\.tabID) == ["qna", "hot", "tech", "node:share", "node:python"])
        model.move(index: 0, delta: 1)
        #expect(model.draft.map(\.tabID) == ["hot", "qna", "tech", "node:share", "node:python"])

        model.remove(index: 4)
        model.remove(index: 3)
        model.remove(index: 2)
        model.remove(index: 1)
        #expect(model.draft.map(\.tabID) == ["hot"])
        model.remove(index: 0)
        #expect(model.draft.map(\.tabID) == ["hot"], "至少保留一个标签")
    }

    @Test("最多 12 个标签：加满之后不能再加，保存仍可点")
    func maxTabs() {
        let api = ScriptedV2exAPI()
        let twelve = (0..<12).map { V2exTab(kind: .node, target: "node\($0)", title: "节点 \($0)") }
        let model = make(api, tabs: twelve)
        #expect(!model.canAddMore)
        model.addHome(V2exTab(kind: .home, target: "tech", title: "技术"))
        model.addNode(NodeOption(name: "share", title: "分享发现"))
        #expect(model.draft.count == 12)
        #expect(!model.saveDisabled)
    }

    @Test("打开时用空词搜一次节点；搜索词去掉两端空白；失败写原因，重试能恢复")
    func searchNodes() async {
        let api = ScriptedV2exAPI()
        let fail = TestBox(true)
        api.nodesHandler = { query in
            if fail.value { throw ApiError(status: 502, message: "读取 V2EX 节点列表失败，请稍后重试") }
            return NodesResponse(items: [NodeOption(name: "share", title: "分享发现 \(query)")])
        }
        let model = make(api)
        await model.searchNodes()
        #expect(api.nodesCalls == [""])
        #expect(model.nodesState == .failed)
        #expect(model.nodesError == "读取 V2EX 节点列表失败，请稍后重试")

        fail.value = false
        model.nodeQuery = "  share  "
        await model.searchNodes()
        #expect(api.nodesCalls == ["", "share"])
        #expect(model.nodesState == .ready)
        #expect(model.nodesError.isEmpty)
        #expect(model.nodeResults.map(\.name) == ["share"])
        #expect(model.nodeResults.first?.title == "分享发现 share")
    }

    @Test("两次搜索同时在途：先发出的旧结果晚到也不覆盖新结果")
    func latestSearchWins() async {
        let api = ScriptedV2exAPI()
        let firstHold = Hold()
        firstHold.isOn = true
        api.nodesHandler = { query in
            if query == "" {
                await firstHold.wait()
                return NodesResponse(items: [NodeOption(name: "old", title: "旧的")])
            }
            return NodesResponse(items: [NodeOption(name: "new", title: "新的")])
        }
        let model = make(api)
        let first = Task { await model.searchNodes() }
        #expect(await eventually { api.nodesCalls.count == 1 })
        model.nodeQuery = "swift"
        await model.searchNodes()
        #expect(model.nodeResults.map(\.name) == ["new"])
        firstHold.release()
        await first.value
        #expect(model.nodeResults.map(\.name) == ["new"])
        #expect(model.nodesState == .ready)
    }

    @Test("保存提交整份草稿，成功提示已保存标签并交回服务器回应")
    func saveSucceeds() async {
        let api = ScriptedV2exAPI()
        let saved = TestBox<[V2exTab]>([])
        api.saveTabsHandler = { tabs in
            saved.value = tabs
            return TabsResponse(tabs: tabs, homeOptions: sampleHomeOptions())
        }
        let toasts = ToastCenter()
        let model = make(api, toasts: toasts)
        model.addHome(V2exTab(kind: .home, target: "tech", title: "技术"))
        let result = await model.save()
        #expect(result?.tabs.map(\.target) == ["hot", "qna", "tech"])
        #expect(saved.value.map(\.target) == ["hot", "qna", "tech"])
        #expect(!model.saving)
        #expect(v2exToastMessages(toasts, .success) == ["已保存标签"])
    }

    @Test("保存失败弹服务器原话，不交回结果，草稿留着；同一刻连点只发一个请求")
    func saveFailureAndSingleFlight() async {
        let api = ScriptedV2exAPI()
        let toasts = ToastCenter()
        let model = make(api, toasts: toasts)
        api.saveTabsHandler = { _ in throw ApiError(status: 400, message: "标签不能重复") }
        let failed = await model.save()
        #expect(failed == nil)
        #expect(model.draft == V2exTab.defaultTabs)
        #expect(v2exToastMessages(toasts, .error) == ["标签不能重复"])
        #expect(!model.saving)

        let hold = Hold()
        hold.isOn = true
        api.saveTabsHandler = { tabs in
            await hold.wait()
            return TabsResponse(tabs: tabs, homeOptions: sampleHomeOptions())
        }
        let first = Task { await model.save() }
        #expect(await eventually { model.saving && hold.count == 1 })
        let second = await model.save()
        #expect(second == nil)
        #expect(api.savedTabs.count == 2, "第二次还在保存中被挡下，不追加请求次数")
        hold.release()
        let result = await first.value
        #expect(result != nil)
    }
}
