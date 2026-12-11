import Foundation

/// PowerAction 是电源请求的动作，也是 `POST /api/monitor/power` 的 `action` 取值；后端只认这两个。
public enum PowerAction: String, Decodable, Sendable, CaseIterable, Identifiable, Equatable {
    case reboot
    case poweroff

    public var id: String { rawValue }
}

/// PowerRequested 是 `POST /api/monitor/power` 的回复：请求已经交给服务器上的辅助服务，不代表已经执行。
public struct PowerRequested: Decodable, Equatable, Sendable {
    public let action: PowerAction

    enum CodingKeys: String, CodingKey {
        case action
    }
}
