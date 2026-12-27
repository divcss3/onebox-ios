import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// V2exTabsEditorModel 是「管理标签」弹层的草稿：添加首页板块或节点、上移下移、移除、搜索节点与保存。
/// 行为逐条对齐 Web 的 `TabsDialog.vue`。
@MainActor @Observable
public final class V2exTabsEditorModel {
    public enum NodesState: Sendable, Equatable {
        case idle
        case loading
        case ready
        case failed
    }

    public private(set) var draft: [V2exTab]
    public let homeOptions: [V2exTab]
    public var nodeQuery = ""
    public private(set) var nodeResults: [NodeOption] = []
    public private(set) var nodesState: NodesState = .idle
    public private(set) var nodesError = ""
    public private(set) var saving = false

    let context: ToolContext
    let api: any V2exAPI
    @ObservationIgnored private var searchGeneration = 0

    static let maxTabs = 12

    public init(
        context: ToolContext, tabs: [V2exTab], homeOptions: [V2exTab], api: (any V2exAPI)? = nil
    ) {
        self.context = context
        self.api = api ?? LiveV2exAPI(client: context.api)
        draft = tabs.map { V2exTab(kind: $0.kind, target: $0.target, title: $0.title) }
        self.homeOptions = homeOptions
    }

    public var canAddMore: Bool { draft.count < Self.maxTabs }
    public var saveDisabled: Bool { draft.isEmpty || saving }

    public func hasTab(kind: V2exTabKind, target: String) -> Bool {
        let wanted = target.lowercased()
        return draft.contains { $0.kind == kind && $0.target.lowercased() == wanted }
    }

    public func addHome(_ option: V2exTab) {
        guard !saving, canAddMore, !hasTab(kind: .home, target: option.target) else { return }
        draft.append(V2exTab(kind: .home, target: option.target, title: option.title))
    }

    public func addNode(_ node: NodeOption) {
        let target = node.name.lowercased()
        guard !saving, canAddMore, !hasTab(kind: .node, target: target) else { return }
        draft.append(
            V2exTab(kind: .node, target: target, title: node.title.isEmpty ? node.name : node.title))
    }

    public func move(index: Int, delta: Int) {
        let target = index + delta
        guard !saving, draft.indices.contains(index), draft.indices.contains(target) else { return }
        let item = draft.remove(at: index)
        draft.insert(item, at: target)
    }

    public func remove(index: Int) {
        guard !saving, draft.count > 1, draft.indices.contains(index) else { return }
        draft.remove(at: index)
    }

    /// searchNodes 用输入框里的词搜节点；晚到的旧结果作废。打开弹层时先搜一次空词拿到热门节点。
    public func searchNodes() async {
        searchGeneration += 1
        let mine = searchGeneration
        nodesState = .loading
        nodesError = ""
        let query = nodeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let result = try await api.searchNodes(query)
            guard mine == searchGeneration, !Task.isCancelled else { return }
            nodeResults = result.items
            nodesState = .ready
        } catch is CancellationError {
            return
        } catch {
            guard mine == searchGeneration, !Task.isCancelled else { return }
            nodesError = describeError(error)
            nodesState = .failed
        }
    }

    /// save 提交整份草稿；成功后提示「已保存标签」并把服务器回的标签交出去，失败由 `perform` 弹原话并保留弹层。
    public func save() async -> TabsResponse? {
        guard !saving, !draft.isEmpty else { return nil }
        saving = true
        defer { saving = false }
        let tabs = draft
        guard let result = await context.perform({ try await self.api.saveTabs(tabs) }) else { return nil }
        context.toasts.success(V2exMessages.tabsSaved)
        return result
    }
}
