import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

public enum VpsSwitchKind: Sendable, Equatable {
    case ingress
    case egress
}

/// VpsViewModel 管「系统管理 → VPS 线路」：线路的增删改，以及外网入口与币安出口两个独立切换。
@MainActor @Observable
public final class VpsViewModel {
    public private(set) var state: LoadState<VpsPayload> = .loading

    public var ingressChoice: Int?
    public var egressChoice: Int?
    public private(set) var switching: VpsSwitchKind?
    public private(set) var ingressFailure = ""
    public private(set) var egressFailure = ""

    public private(set) var formOpen = false
    public private(set) var editingID: Int?
    public var name = ""
    public var ip = ""
    public var proxyURL = ""
    public private(set) var formFailure = ""
    public private(set) var saving = false
    public private(set) var confirmingDeleteID: Int?
    public private(set) var deletingID: Int?
    public private(set) var listFailure = ""

    private let api: any SystemAPI
    private let toasts: ToastCenter
    @ObservationIgnored private var hasLoaded = false

    public init(context: ToolContext, api: (any SystemAPI)? = nil) {
        self.api = api ?? LiveSystemAPI(client: context.api)
        toasts = context.toasts
    }

    public var payload: VpsPayload? { state.value }
    public var nodes: [VpsNode] { payload?.nodes ?? [] }

    public func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await load()
    }

    public func load() async {
        state.restart()
        do {
            apply(try await api.vps())
        } catch is CancellationError {
            hasLoaded = false
        } catch {
            state.finish(.failure(error))
        }
    }

    private func apply(_ next: VpsPayload) {
        state = .loaded(next)
        if let id = next.ingressNodeID, next.nodes.contains(where: { $0.id == id }) {
            ingressChoice = id
        } else {
            ingressChoice = next.nodes.first?.id
        }
        if let id = next.egressNodeID, next.nodes.contains(where: { $0.id == id }) {
            egressChoice = id
        } else {
            egressChoice = next.nodes.first?.id
        }
        if let confirmingDeleteID, !next.nodes.contains(where: { $0.id == confirmingDeleteID }) {
            self.confirmingDeleteID = nil
        }
    }

    public func nodeName(_ id: Int?) -> String {
        guard let id else { return "" }
        return nodes.first { $0.id == id }?.name ?? ""
    }

    public var ingressCurrent: String {
        guard let payload else { return "" }
        if let id = payload.ingressNodeID {
            return nodeName(id).isEmpty ? SystemMessages.vpsUnknownNode : nodeName(id)
        }
        return SystemMessages.vpsNoIngressRecord
    }

    public var egressCurrent: String {
        guard let payload else { return "" }
        if let id = payload.egressNodeID {
            return nodeName(id).isEmpty ? SystemMessages.vpsUnknownNode : nodeName(id)
        }
        return payload.egressProxySet ? SystemMessages.vpsCustom : SystemMessages.vpsUnset
    }

    public func isIngress(_ node: VpsNode) -> Bool { payload?.ingressNodeID == node.id }
    public func isEgress(_ node: VpsNode) -> Bool { payload?.egressNodeID == node.id }

    public func beginAdd() {
        guard !saving else { return }
        editingID = nil
        name = ""
        ip = ""
        proxyURL = ""
        formFailure = ""
        formOpen = true
    }

    public func beginEdit(_ node: VpsNode) {
        guard !saving else { return }
        editingID = node.id
        name = node.name
        ip = node.ip
        proxyURL = node.proxyURL
        formFailure = ""
        formOpen = true
    }

    public func cancelForm() {
        guard !saving else { return }
        formOpen = false
        formFailure = ""
    }

    public func saveNode() async {
        guard !saving, formOpen else { return }
        saving = true
        formFailure = ""
        let editing = editingID
        let input = VpsNodeInput(name: name, ip: ip, proxyURL: proxyURL)
        do {
            let next: VpsPayload
            if let editing {
                next = try await api.updateVpsNode(id: editing, input)
            } else {
                next = try await api.addVpsNode(input)
            }
            apply(next)
            formOpen = false
            toasts.success(editing == nil ? SystemMessages.vpsAdded : SystemMessages.vpsSaved)
        } catch is CancellationError {
            // 用户离开页面：保留表单，下次再试。
        } catch {
            formFailure = describeError(error)
        }
        saving = false
    }

    public func cancelDelete() {
        guard deletingID == nil else { return }
        confirmingDeleteID = nil
    }

    public func askOrDelete(_ node: VpsNode) async {
        guard deletingID == nil else { return }
        if confirmingDeleteID != node.id {
            confirmingDeleteID = node.id
            return
        }
        deletingID = node.id
        listFailure = ""
        do {
            apply(try await api.removeVpsNode(id: node.id))
            toasts.success(SystemMessages.vpsDeleted)
        } catch is CancellationError {
            // 忽略取消。
        } catch {
            listFailure = describeError(error)
        }
        deletingID = nil
    }

    public func switchIngress() async {
        guard switching == nil, let nodeID = ingressChoice else { return }
        switching = .ingress
        ingressFailure = ""
        do {
            apply(try await api.switchVpsIngress(nodeID: nodeID))
            toasts.success(SystemMessages.vpsIngressSwitched)
        } catch is CancellationError {
            // 忽略取消。
        } catch {
            ingressFailure = describeError(error)
        }
        switching = nil
    }

    public func switchEgress() async {
        guard switching == nil, let nodeID = egressChoice else { return }
        switching = .egress
        egressFailure = ""
        do {
            apply(try await api.switchVpsEgress(nodeID: nodeID))
            toasts.success(SystemMessages.vpsEgressSwitched)
        } catch is CancellationError {
            // 忽略取消。
        } catch {
            egressFailure = describeError(error)
        }
        switching = nil
    }
}
