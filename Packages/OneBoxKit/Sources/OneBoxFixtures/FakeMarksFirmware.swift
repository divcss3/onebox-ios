import Foundation

/// FakeMarksFirmware 是按固件 `extrnal/weizhang/src/main.cpp` 的 `handleCommand` 写的假设备：一行命令进、若干行回应出，
/// 外面再包一层「20 字节一包」的通知，所以经蓝牙传输的整条链路（切包、拼行、命令与回应）都能在没有硬件的地方走一遍。
/// 它与 `scripts/weizhang-minapp-fakes.mjs` 里的 `createFakeFirmware` 是同一份行为的两种写法。
///
/// 只给夹具模式与单元测试用：蓝牙口令、设备编号都是明显的假值。
@MainActor
public final class FakeMarksFirmware {
    /// Record 是设备上的一条打点。`uptimeAgoMs` 表示「本次开机内多久之前按的」：`epochMs` 为 0 的记录在设备对时之后据此补出时间。
    public struct Record: Equatable, Sendable {
        public var id: Int
        public var epochMs: Int
        public var source: String
        public var uptimeAgoMs: Int?

        public init(id: Int, epochMs: Int, source: String = "RF", uptimeAgoMs: Int? = nil) {
            self.id = id
            self.epochMs = epochMs
            self.source = source
            self.uptimeAgoMs = uptimeAgoMs
        }
    }

    /// batchDeleteLimit 与固件 `main.cpp` 的 `BATCH_DELETE_LIMIT` 一致。
    public static let batchDeleteLimit = 40
    /// notificationSize 是一包通知的字节数：固件默认 MTU 23，一次通知最多 20 字节。
    public static let notificationSize = 20

    public var passcode: String
    public var deviceID: String
    public var capacity: Int
    public var clockSynced: Bool
    /// failsWrites 为真时，删除与清空都回 `SAVE_FAILED`（设备写存储失败），记录原样留着。
    public var failsWrites = false
    public private(set) var records: [Record]
    /// commandLog 是收到的每条（口令正确或不正确的都算）命令，去掉口令后按键名排序的 JSON；测试用它断言手机只发了该发的命令。
    public private(set) var commandLog: [String] = []

    private var nextID: Int
    private var inbox = Data()

    public init(
        passcode: String = "fixture-ble-token", deviceID: String = "AA:BB:CC:DD:EE:FF", capacity: Int = 100,
        clockSynced: Bool = true, records: [Record] = []
    ) {
        self.passcode = passcode
        self.deviceID = deviceID
        self.capacity = capacity
        self.clockSynced = clockSynced
        self.records = records
        nextID = (records.map(\.id).max() ?? 0) + 1
    }

    // MARK: 链路

    /// receive 收下手机写来的一包字节，凑满一行就执行，返回设备要通知出去的各包（每包不超过 20 字节）。
    public func receive(_ chunk: Data) -> [Data] {
        inbox.append(chunk)
        var out: [String] = []
        while let newline = inbox.firstIndex(of: 10) {
            let lineBytes = inbox[inbox.startIndex..<newline]
            inbox = Data(inbox[inbox.index(after: newline)...])
            let line = String(decoding: lineBytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if !line.isEmpty { out += handle(line: line) }
        }
        return Self.notifications(for: out)
    }

    /// press 是遥控器被按下：设备把记录存下并推一条 `recorded` 事件；存满了只推 `FULL`。
    public func press(epochMs: Int? = nil) -> [Data] {
        guard records.count < capacity else { return Self.notifications(for: [error("FULL"), info()]) }
        let record = Record(id: nextID, epochMs: epochMs ?? (clockSynced ? Self.nowMs() : 0))
        nextID += 1
        records.append(record)
        let event = json([
            "type": "event", "event": "recorded", "id": record.id, "epochMs": record.epochMs, "source": record.source,
        ])
        return Self.notifications(for: [event, info()])
    }

    /// notifications 把若干行切成 20 字节一包的通知：每行末尾加换行，一行可能跨好几包。
    public static func notifications(for lines: [String]) -> [Data] {
        lines.flatMap { line -> [Data] in
            let bytes = Array((line + "\n").utf8)
            return stride(from: 0, to: bytes.count, by: notificationSize).map {
                Data(bytes[$0..<min($0 + notificationSize, bytes.count)])
            }
        }
    }

    // MARK: 命令

    /// handle 执行一行命令，返回回应的各行；口令不对时什么都不动。
    public func handle(line: String) -> [String] {
        guard
            let data = line.data(using: .utf8),
            let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let cmd = doc["cmd"] as? String
        else { return [error("BAD_CMD")] }
        var logged = doc
        logged["auth"] = nil
        commandLog.append(json(logged))
        guard (doc["auth"] as? String) == passcode else { return [error("AUTH_FAILED")] }

        switch cmd {
        case "syncTime":
            guard let epoch = Self.integer(doc["epochMs"]) else { return [error("BAD_CMD")] }
            clockSynced = true
            for index in records.indices where records[index].epochMs == 0 {
                if let ago = records[index].uptimeAgoMs { records[index].epochMs = epoch - ago }
            }
            return [ack("syncTime"), info()]
        case "list":
            return [info(), json(["type": "listStart", "count": records.count])]
                + records.map {
                    json(["type": "record", "id": $0.id, "epochMs": $0.epochMs, "source": $0.source])
                } + [json(["type": "listEnd", "count": records.count])]
        case "delete":
            guard let raw = doc["ids"] as? [Any] else { return [error("BAD_CMD")] }
            let ids = raw.compactMap { Self.integer($0) }
            guard raw.count <= Self.batchDeleteLimit, ids.count == raw.count else { return [error("BAD_CMD")] }
            if failsWrites { return [error("SAVE_FAILED")] }
            let before = records.count
            records.removeAll { ids.contains($0.id) }
            return [ack("delete", ["removed": before - records.count]), info()]
        case "clear":
            if failsWrites { return [error("SAVE_FAILED")] }
            if let upTo = Self.integer(doc["upToId"]) {
                let before = records.count
                records.removeAll { $0.id <= upTo }
                return [ack("clear", ["removed": before - records.count]), info()]
            }
            records = []
            return [ack("clear"), info()]
        default:
            return [error("BAD_CMD")]
        }
    }

    // MARK: 回应的写法

    private func info() -> String {
        json([
            "type": "info", "deviceId": deviceID, "capacity": capacity, "count": records.count,
            "full": records.count >= capacity, "clockSynced": clockSynced,
        ])
    }

    private func ack(_ cmd: String, _ extra: [String: Any] = [:]) -> String {
        json(["type": "ack", "cmd": cmd].merging(extra) { _, new in new })
    }

    private func error(_ code: String) -> String {
        json(["type": "error", "code": code])
    }

    private func json(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double == double.rounded() else { return nil }
        return Int(double)
    }

    private static func nowMs() -> Int {
        Int(Date().timeIntervalSince1970 * 1000)
    }
}
