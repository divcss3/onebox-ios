import Foundation

// 本文件是 `GET /api/monitor/windows/snapshot`、`/api/monitor/windows/power` 的线上形状，字段与 Web `types.ts`、
// 后端 `monitor/windows.go` 逐项一致；`CodingKeys` 都显式写出。

/// Windows 电源命令在服务端的状态：等待程序领取、已随上报应答递出、过期作废。
public enum WindowsPowerCommandState: String, Decodable, Sendable, Equatable {
    case pending
    case delivered
    case expired
}

/// Windows 电源命令只能关机或重启；网络唤醒不进队列。
public enum WindowsPowerCommandAction: String, Decodable, Sendable, Equatable {
    case shutdown
    case reboot
}

/// WindowsPowerCommand 是最近一条关机 / 重启命令。
public struct WindowsPowerCommand: Decodable, Sendable, Equatable {
    public let id: String
    public let action: WindowsPowerCommandAction
    public let state: WindowsPowerCommandState
    public let requestedAt: Int
    public let deliveredAt: Int?

    enum CodingKeys: String, CodingKey {
        case id, action, state
        case requestedAt = "requested_at"
        case deliveredAt = "delivered_at"
    }
}

/// WindowsChannel 是 Windows 上报端口此刻的状态；监听地址与密钥在系统管理里配置。
public struct WindowsChannel: Decodable, Sendable, Equatable {
    public let listening: Bool
    public let address: String
    public let listenError: String
    public let keySet: Bool

    enum CodingKeys: String, CodingKey {
        case listening, address
        case listenError = "listen_error"
        case keySet = "key_set"
    }
}

/// WindowsStatus 是 Windows 主机的状态：在线与否、最近上报和最近的电源命令。
/// 离线时 `snapshot` 仍是最后一次收到的读数（`age` 会越来越大），从没上报过时才是 nil。
public struct WindowsStatus: Decodable, Sendable, Equatable {
    public let online: Bool
    public let name: String
    public let lastSeen: Int
    public let agentVersion: String
    public let mac: String
    public let command: WindowsPowerCommand?
    public let channel: WindowsChannel
    public let snapshot: Snapshot?

    enum CodingKeys: String, CodingKey {
        case online, name, mac, command, channel, snapshot
        case lastSeen = "last_seen"
        case agentVersion = "agent_version"
    }
}

/// WindowsPowerAction 是 Windows 的电源操作：wake 发网络唤醒包，shutdown / reboot 随下次上报递给 Windows 程序。
public enum WindowsPowerAction: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case wake
    case shutdown
    case reboot

    public var id: String { rawValue }
}

/// WindowsPowerAccepted 是 `POST /api/monitor/windows/power` 的回复：wake 没有命令编号。
public struct WindowsPowerAccepted: Decodable, Sendable, Equatable {
    public let action: WindowsPowerAction
    public let id: String?

    enum CodingKeys: String, CodingKey {
        case action, id
    }
}
