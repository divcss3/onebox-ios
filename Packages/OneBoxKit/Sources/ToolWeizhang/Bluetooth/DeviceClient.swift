import Foundation

/// DeviceClientOptions 是命令的等待时间，默认值与 Web 的 `ble/device.ts` 一致。
public struct DeviceClientOptions: Sendable {
    /// timeout 是一般命令等回应最多多久。
    public var timeout: Duration
    /// listTimeout 是读列表最多等多久：记录多时设备要一条条发，比别的命令慢。
    public var listTimeout: Duration

    public init(timeout: Duration = .seconds(8), listTimeout: Duration = .seconds(20)) {
        self.timeout = timeout
        self.listTimeout = listTimeout
    }
}

/// DeviceClient 在 `BleLink` 之上讲设备的命令协议：每条命令是一行 JSON，带着蓝牙口令（`auth`），设备回一到多行。
/// 对应 Web 的 `ble/device.ts`。设备的回应没有序号，所以同一时刻只放一条命令在路上，别的排队。
///
/// 命令的回应、超时与断线都在这里变成 `BleError`；设备主动发来的消息（按键时的 `event`、存储已满的 `error`）从 `onMessage` 出来。
@MainActor
public final class DeviceClient {
    /// batchDeleteLimit 是一条 `delete` 命令最多带几个编号（固件的上限）；更多的由 `deleteRecords` 自己分批。
    public static let batchDeleteLimit = 40

    /// onMessage 收到设备的每一条消息，包括正被某条命令等着的那些。
    public var onMessage: ((DeviceMessage) -> Void)?
    /// onClose 在连接意外断开时被调用一次。
    public var onClose: (() -> Void)?

    private struct Pending {
        let id: Int
        let until: (DeviceMessage) -> Bool
        var messages: [DeviceMessage]
        let continuation: CheckedContinuation<[DeviceMessage], any Error>
        let timer: Task<Void, Never>
    }

    private let link: BleLink
    private let passcode: String
    private let clock: any Clock<Duration>
    private let options: DeviceClientOptions
    private var pending: Pending?
    private var nextRequestID = 1
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var closed = false

    public init(
        link: BleLink, passcode: String, options: DeviceClientOptions = DeviceClientOptions(),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.link = link
        self.passcode = passcode
        self.options = options
        self.clock = clock
        link.onLine = { [weak self] line in self?.receive(line) }
        link.onClose = { [weak self] in self?.linkClosed() }
    }

    public var isConnected: Bool { !closed && link.isConnected }

    /// connect 找设备并连上，返回设备的名字。
    public func connect() async throws -> String {
        try await link.connect()
    }

    /// close 主动断开；等着回应的命令一律以 `.disconnected` 结束。
    public func close() async {
        closed = true
        settle(error: BleError(.disconnected))
        await link.close()
    }

    /// syncTime 把手机的时间告诉设备：设备重启后没对过时间，对完之后按的记录才有时间。
    public func syncTime(nowMs: Int) async throws {
        _ = try await request("syncTime", ["epochMs": nowMs], until: Self.acks("syncTime"), timeout: options.timeout)
    }

    /// list 读出设备上的全部记录与它对自己的描述（设备没发 `info` 就是 nil）。
    /// 描述取最后一条：对时的回应里也跟着一条 `info`，可能夹在这次回应之前到达。
    public func list() async throws -> (info: DeviceInfo?, records: [DeviceRecord]) {
        let messages = try await request(
            "list", [:], until: { $0.type == "listEnd" }, timeout: options.listTimeout)
        let info = messages.last(where: { $0.type == "info" })?.info
        return (info, messages.compactMap(\.record))
    }

    /// deleteRecords 按设备的记录编号删，一次最多 `batchDeleteLimit` 个，多的自动分批；返回设备说删掉了几条。
    public func deleteRecords(_ ids: [Int]) async throws -> Int {
        var removed = 0
        var start = 0
        while start < ids.count {
            let end = min(start + Self.batchDeleteLimit, ids.count)
            let messages = try await request(
                "delete", ["ids": Array(ids[start..<end])], until: Self.acks("delete"), timeout: options.timeout)
            removed += messages.last?.removed ?? 0
            start = end
        }
        return removed
    }

    /// clearUpTo 清掉编号不超过 `maxID` 的全部记录：清空时设备可能又记下了新的，没读到过的不能一起删。
    public func clearUpTo(_ maxID: Int) async throws -> Int {
        let messages = try await request(
            "clear", ["upToId": maxID], until: Self.acks("clear"), timeout: options.timeout)
        return messages.last?.removed ?? 0
    }

    private static func acks(_ cmd: String) -> (DeviceMessage) -> Bool {
        { $0.type == "ack" && $0.cmd == cmd }
    }

    private func request(
        _ cmd: String, _ fields: [String: Any], until: @escaping (DeviceMessage) -> Bool, timeout: Duration
    ) async throws -> [DeviceMessage] {
        await acquire()
        defer { release() }
        guard !closed else { throw BleError(.disconnected) }
        let line = Self.encode(cmd: cmd, fields: fields, passcode: passcode)
        let id = nextRequestID
        nextRequestID += 1
        return try await withCheckedThrowingContinuation { continuation in
            let timer = Task { [weak self, clock] in
                do { try await clock.sleep(for: timeout) } catch { return }
                self?.settle(id: id, error: BleError(.timeout))
            }
            pending = Pending(id: id, until: until, messages: [], continuation: continuation, timer: timer)
            Task { [weak self] in
                guard let self else { return }
                do {
                    try await link.send(line)
                } catch {
                    settle(id: id, error: (error as? BleError) ?? BleError(.writeFailed))
                }
            }
        }
    }

    /// encode 拼出一条命令的那一行：口令放在每条命令里，设备不记「这个连接已通过」。
    static func encode(cmd: String, fields: [String: Any], passcode: String) -> String {
        var object = fields
        object["cmd"] = cmd
        object["auth"] = passcode
        let data =
            (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]))
            ?? Data()
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    private func receive(_ line: String) {
        guard let message = DeviceMessage(line: line) else { return }
        if let current = pending {
            if message.type == "error", let code = message.code.flatMap(BleErrorCode.deviceCode) {
                settle(id: current.id, error: BleError(code))
            } else {
                pending?.messages.append(message)
                if current.until(message), let done = pending {
                    settle(id: current.id, value: done.messages)
                }
            }
        }
        onMessage?(message)
    }

    private func linkClosed() {
        guard !closed else { return }
        closed = true
        settle(error: BleError(.disconnected))
        onClose?()
    }

    /// settle 结束正在等的命令；`id` 对不上（它已经因别的原因结束了）就什么也不做。
    private func settle(id: Int? = nil, error: (any Error)? = nil, value: [DeviceMessage] = []) {
        guard let current = pending, id == nil || current.id == id else { return }
        pending = nil
        current.timer.cancel()
        if let error {
            current.continuation.resume(throwing: error)
        } else {
            current.continuation.resume(returning: value)
        }
    }

    private func acquire() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if waiters.isEmpty {
            busy = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
