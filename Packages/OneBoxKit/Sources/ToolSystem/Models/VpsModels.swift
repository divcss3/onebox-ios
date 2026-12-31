import Foundation

/// VpsNode 是「系统管理 → VPS 线路」里维护的一条线路：外网入口用它的 IP，币安出口用家里的本地隧道地址。
public struct VpsNode: Sendable, Equatable, Identifiable, Decodable {
    public let id: Int
    public let name: String
    public let ip: String
    public let proxyURL: String
    public let createdAt: String
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, ip
        case proxyURL = "proxy_url"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// VpsPayload 是 `GET /api/system/vps` 与每次修改之后的完整状态。
public struct VpsPayload: Sendable, Equatable, Decodable {
    public let nodes: [VpsNode]
    public let ingressNodeID: Int?
    public let egressNodeID: Int?
    public let egressProxySet: Bool
    public let domain: String

    enum CodingKeys: String, CodingKey {
        case nodes, domain
        case ingressNodeID = "ingress_node_id"
        case egressNodeID = "egress_node_id"
        case egressProxySet = "egress_proxy_set"
    }
}

/// VpsNodeInput 是添加或修改线路的请求体。
public struct VpsNodeInput: Sendable, Equatable, Encodable {
    public let name: String
    public let ip: String
    public let proxyURL: String

    public init(name: String, ip: String, proxyURL: String) {
        self.name = name
        self.ip = ip
        self.proxyURL = proxyURL
    }

    enum CodingKeys: String, CodingKey {
        case name, ip
        case proxyURL = "proxy_url"
    }
}

/// VpsSwitchBody 是切换外网入口或币安出口的请求体。
struct VpsSwitchBody: Sendable, Equatable, Encodable {
    let nodeID: Int

    enum CodingKeys: String, CodingKey {
        case nodeID = "node_id"
    }
}
