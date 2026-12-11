import Foundation

// 设备（ESP32 固件）在蓝牙上说的话，对应 Web 的 `ble/device.ts`。
// 一行一条 JSON，字段名由固件定（驼峰），所以这里不用 `CodingKeys` 的改名，而是手工挑字段：
// 设备发来的东西没有版本号，字段缺了或类型不对要当作「没有」，不能让一条坏消息把整个连接拖垮。

/// DeviceInfo 是设备对自己的描述（`info` 消息）。
public struct DeviceInfo: Sendable, Equatable {
    /// deviceID 是设备自己报的编号（MAC），上报时作为 `device_id`；没报就是空串。
    public var deviceID: String
    /// capacity 是设备最多存几条；存满了新的按键不再记录。
    public var capacity: Int
    public var count: Int
    public var full: Bool
    /// clockSynced 为假说明设备重启后还没对过时间：这期间按的记录没有绝对时间。
    public var clockSynced: Bool

    public init(deviceID: String = "", capacity: Int = 0, count: Int = 0, full: Bool = false, clockSynced: Bool = false)
    {
        self.deviceID = deviceID
        self.capacity = capacity
        self.count = count
        self.full = full
        self.clockSynced = clockSynced
    }
}

/// DeviceRecord 是设备上存着的一条打点。
public struct DeviceRecord: Sendable, Equatable, Identifiable {
    /// id 是设备自己的记录编号（`recordId`），删除命令认它。
    public let id: Int
    /// epochMs 是 UTC 毫秒；0 表示设备按下那一刻还不知道现在几点，这样的记录不能上报。
    public let epochMs: Int
    /// source 是固件给的来源（遥控器按键是 `RF`）；设备没给就是空串，原样交给服务器。
    public let source: String

    public init(id: Int, epochMs: Int, source: String = "RF") {
        self.id = id
        self.epochMs = epochMs
        self.source = source
    }

    /// timeKnown 为假的记录没有可用的时间。
    public var timeKnown: Bool { epochMs > 0 }
}

/// DeviceMessage 是设备发来的一行，按 `type` 区分：`info`、`record`、`listStart`、`listEnd`、`ack`、`error`、`event`。
public struct DeviceMessage: Sendable, Equatable {
    public let type: String
    public let cmd: String?
    public let code: String?
    public let event: String?
    public let removed: Int
    public let id: Int?
    public let epochMs: Int
    public let source: String
    public let info: DeviceInfo

    /// init 解析一行；不是 JSON 对象，或者没有字符串的 `type`，就返回 nil（固件的调试输出不会走到蓝牙上，但不赌这一点）。
    public init?(line: String) {
        guard
            let data = line.data(using: .utf8),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let type = object["type"] as? String
        else { return nil }
        self.type = type
        cmd = object["cmd"] as? String
        code = object["code"] as? String
        event = object["event"] as? String
        removed = Self.integer(object["removed"]) ?? 0
        id = Self.integer(object["id"])
        epochMs = Self.integer(object["epochMs"]) ?? 0
        source = (object["source"] as? String) ?? ""
        info = DeviceInfo(
            deviceID: (object["deviceId"] as? String) ?? "", capacity: Self.integer(object["capacity"]) ?? 0,
            count: Self.integer(object["count"]) ?? 0, full: Self.bool(object["full"]),
            clockSynced: Self.bool(object["clockSynced"]))
    }

    /// record 把一条 `record` 消息变成记录；没有编号的不算。
    var record: DeviceRecord? {
        guard type == "record", let id else { return nil }
        return DeviceRecord(id: id, epochMs: epochMs, source: source)
    }

    /// 只认有限的数字；布尔在 `JSONSerialization` 里也是 `NSNumber`，要排除掉，免得 `true` 被当成 1。
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, abs(double) < 9e15 else { return nil }
        return Int(double)
    }

    private static func bool(_ value: Any?) -> Bool {
        (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false
    }
}
