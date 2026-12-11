import Foundation
import Observation
import OneBoxCore

/// MarksDeviceModel 是「设备蓝牙」那一块的状态，逻辑对应 Web 的 `MarksDevice.vue`：手机经蓝牙直接连设备，
/// 读出设备上的记录、对时、上报并从设备上清除、删除、清空。
/// 上报由 OneBox 带着上报口令去报（手机上没有这个口令），手机只负责把设备上的记录读出来、再把云服务收下的从设备上删掉；
/// 蓝牙口令只防着附近的人经蓝牙翻动设备，存在钥匙串里，直接显示。
@MainActor @Observable
public final class MarksDeviceModel {
    public enum Phase: Sendable, Equatable {
        case idle
        case connecting
        case connected
    }

    /// Work 是正在做的事；一次只做一件事，做的时候按钮置灰。
    public enum Work: Sendable, Equatable {
        case report
        case refresh
        case clear
        case remove
    }

    /// Row 是设备上的一条记录在列表里的样子：北京时间或「时间未知」。
    public struct Row: Identifiable, Equatable, Sendable {
        public let id: Int
        public let time: String
        public let unknown: Bool
    }

    /// maxReportRecords 是一次上报最多几条：服务器一次只收 100 条，设备本来也最多存 100 条。
    static let maxReportRecords = 100

    public private(set) var phase: Phase = .idle
    public private(set) var work: Work?
    public private(set) var deviceName = ""
    public private(set) var info = DeviceInfo()
    public private(set) var records: [DeviceRecord] = []
    public private(set) var notice: MarksNotice?
    public private(set) var passcode: String
    /// draft 是口令输入框里的内容。
    public var draft = ""
    public var changingPasscode = false
    public var confirmingClear = false

    /// onReported 在一次上报之后被调用：云服务里的列表多了几条，页面要重新读。
    public var onReported: (@MainActor () -> Void)?

    private let services: WeizhangDeviceServices
    private let passcodes: BlePasscodeStore
    private let api: any WeizhangMarksAPI
    private let clock: any Clock<Duration>
    private let linkOptions: BleLinkOptions
    private let clientOptions: DeviceClientOptions
    private let nowMs: @Sendable () -> Int
    private var device: DeviceClient?
    /// attempt 是正在进行的连接，「取消」要能够叫停它。
    private var attempt: Task<Void, Never>?
    private var cancelRequested = false

    public init(
        services: WeizhangDeviceServices, api: any WeizhangMarksAPI, clock: any Clock<Duration> = ContinuousClock(),
        linkOptions: BleLinkOptions = BleLinkOptions(), clientOptions: DeviceClientOptions = DeviceClientOptions(),
        nowMs: @escaping @Sendable () -> Int = { Int(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.services = services
        self.passcodes = BlePasscodeStore(secrets: services.passcodes)
        self.api = api
        self.clock = clock
        self.linkOptions = linkOptions
        self.clientOptions = clientOptions
        self.nowMs = nowMs
        self.passcode = BlePasscodeStore(secrets: services.passcodes).read()
    }

    // MARK: 给界面看的

    public var connected: Bool { phase == .connected }
    public var working: Bool { work != nil }

    /// rows 是设备上的记录，新的在前。
    public var rows: [Row] {
        records.sorted { $0.id > $1.id }.map {
            Row(
                id: $0.id,
                time: $0.timeKnown ? WeizhangFormat.markTime(epochMs: $0.epochMs) : WeizhangMessages.deviceUnknownTime,
                unknown: !$0.timeKnown)
        }
    }

    public var unknownCount: Int { records.filter { !$0.timeKnown }.count }

    public var statusText: String {
        switch phase {
        case .connecting: WeizhangMessages.deviceConnecting
        case .connected: WeizhangMessages.deviceConnected(deviceName)
        case .idle: WeizhangMessages.deviceNotConnected
        }
    }

    public var infoText: String {
        WeizhangMessages.deviceInfo(
            id: info.deviceID.isEmpty ? "—" : info.deviceID, count: records.count,
            capacity: info.capacity > 0 ? info.capacity : 100, unknown: unknownCount)
    }

    public var workText: String? {
        switch work {
        case .report: WeizhangMessages.deviceReporting
        case .refresh: WeizhangMessages.deviceRefreshing
        case .clear: WeizhangMessages.deviceClearing
        case .remove: WeizhangMessages.deviceRemoving
        case nil: nil
        }
    }

    /// showsPasscodeField 为真时摆出口令输入框：还没有口令，或者用户要换。
    public var showsPasscodeField: Bool { passcode.isEmpty || changingPasscode }

    public var canSavePasscode: Bool { !WeizhangFormat.trimmed(draft).isEmpty }

    // MARK: 口令

    public func savePasscode() {
        let value = WeizhangFormat.trimmed(draft)
        guard !value.isEmpty else { return }
        do {
            try passcodes.write(value)
            notice = nil
        } catch {
            // 存不下也让这次打开里能用，只是下次要再输一次。
            notice = MarksNotice(.warn, WeizhangMessages.devicePasscodeSaveFailed)
        }
        passcode = value
        draft = ""
        changingPasscode = false
    }

    public func forgetPasscode() {
        try? passcodes.clear()
        passcode = ""
        changingPasscode = false
    }

    // MARK: 连接

    /// connect 找设备、连上、对时、读出记录；失败都翻成一句人话放在 `notice` 里。
    /// 用户取消不是故障，不说什么；口令不对时直接把改口令的输入框摆出来。
    public func connect() async {
        guard phase == .idle, !passcode.isEmpty else { return }
        phase = .connecting
        notice = nil
        cancelRequested = false
        let running = Task { await self.establish() }
        attempt = running
        await running.value
        attempt = nil
    }

    /// cancelConnect 叫停正在进行的连接（找设备最多要等 10 秒）。
    public func cancelConnect() {
        guard phase == .connecting else { return }
        cancelRequested = true
        attempt?.cancel()
        if let device {
            Task { await device.close() }
        }
    }

    private func establish() async {
        let link = BleLink(transport: services.makeTransport(), options: linkOptions, clock: clock)
        let client = DeviceClient(link: link, passcode: passcode, options: clientOptions, clock: clock)
        client.onMessage = { [weak self] message in self?.receive(message) }
        client.onClose = { [weak self, weak client] in
            guard let client else { return }
            self?.closed(client)
        }
        device = client
        do {
            let name = try await client.connect()
            // 先对时：设备在没有时钟时按下的记录靠它补出时间，同时也验证了蓝牙口令。
            try await client.syncTime(nowMs: nowMs())
            try await reload(client)
            guard !cancelRequested else { throw BleError(.cancelled) }
            deviceName = name
            phase = .connected
        } catch {
            device = nil
            await client.close()
            phase = .idle
            let code = (error as? BleError)?.code
            if cancelRequested || error is CancellationError || code == .cancelled { return }
            say(.error, describeBleError(error))
            if code == .authFailed { changingPasscode = true }
        }
    }

    /// disconnect 主动断开，列表也清掉。
    public func disconnect() async {
        let current = device
        device = nil
        records = []
        phase = .idle
        work = nil
        confirmingClear = false
        notice = nil
        await current?.close()
    }

    /// shutdown 是弹层关了：设备同一时刻只接一个连接，不放掉的话小程序连不上。
    public func shutdown() async {
        cancelConnect()
        await attempt?.value
        await disconnect()
    }

    /// closed 是连接意外断开（设备重启、离得太远）；连接过程中的断开由 `establish` 自己处理。
    private func closed(_ client: DeviceClient) {
        guard device === client, phase != .connecting else { return }
        device = nil
        phase = .idle
        work = nil
        confirmingClear = false
        say(.error, WeizhangMessages.deviceLost)
    }

    // MARK: 设备主动推的

    private func receive(_ message: DeviceMessage) {
        if message.type == "event", message.event == "recorded", let id = message.id {
            // 遥控器按下时多一行；已经有了（刚读到又推了一次）就不重复。
            guard !records.contains(where: { $0.id == id }) else { return }
            records.append(DeviceRecord(id: id, epochMs: message.epochMs, source: message.source))
        } else if message.type == "error", message.code == "FULL" {
            info.full = true
            say(.warn, WeizhangMessages.deviceFull)
        }
    }

    // MARK: 命令

    public func refresh() async {
        await run(.refresh) { client in try await self.reload(client) }
    }

    public func remove(_ id: Int) async {
        await run(.remove) { client in
            _ = try await client.deleteRecords([id])
            try await self.reload(client)
        }
    }

    /// clearDevice 只清到此刻读到的最大编号：确认的这几秒里新按下的不会被一起清掉。
    public func clearDevice() async {
        let newest = records.map(\.id).max() ?? 0
        confirmingClear = false
        await run(.clear) { client in
            let removed = try await client.clearUpTo(newest)
            try await self.reload(client)
            self.say(.ok, WeizhangMessages.deviceCleared(removed))
        }
    }

    /// report 把设备上有时间的记录从旧到新交给 OneBox 去报，云服务收下的再从设备上删掉；时间未知的不报，留在设备上。
    public func report() async {
        await run(.report) { client in
            // 以此刻设备上的为准重读一遍：列表可能是几分钟前的。
            try await self.reload(client)
            let known = self.records.filter(\.timeKnown).sorted { $0.id < $1.id }
            let skipped = self.records.count - known.count
            guard !known.isEmpty else {
                if skipped > 0 {
                    self.say(.warn, WeizhangMessages.deviceAllUnknown(skipped))
                } else {
                    self.say(.ok, WeizhangMessages.deviceNoRecords)
                }
                return
            }
            let deviceID = self.info.deviceID
            guard !deviceID.isEmpty else { throw BleError(.noDeviceID) }

            let batch = Array(known.prefix(Self.maxReportRecords))
            let result = try await self.api.reportMarks(
                deviceID: deviceID,
                records: batch.map { WeizhangReportRecord(recordId: $0.id, epochMs: $0.epochMs, source: $0.source) })
            // 云服务那份列表此刻已经多了几条：后面从设备上删得成不成，页面都要重新读。
            self.onReported?()
            // 先上报、后删除：上报成功而删除没成，下次最多重复上报一次，云服务会去重；反过来就会丢记录。
            var removed = 0
            do {
                removed = try await client.deleteRecords(result.uploadedIDs)
            } catch {
                throw BleError(
                    .uploadedNotDeleted,
                    message: WeizhangMessages.deviceUploadedNotDeleted(
                        uploaded: result.uploaded, reason: describeBleError(error)))
            }
            try await self.reload(client)
            self.summarize(result, removed: removed, skipped: skipped, leftover: known.count - batch.count)
        }
    }

    /// summarize 把上报的结果说成一句话：全部成功是 ok，有保留是 warn，有没报成的是 error。
    private func summarize(_ result: WeizhangReportResult, removed: Int, skipped: Int, leftover: Int) {
        var parts = [
            WeizhangMessages.deviceReported(uploaded: result.uploaded, duplicated: result.duplicated, removed: removed)
        ]
        if !result.failure.isEmpty { parts.append(WeizhangMessages.deviceReportFailure(result.failure)) }
        if leftover > 0 { parts.append(WeizhangMessages.deviceReportLeftover(leftover)) }
        if skipped > 0 { parts.append(WeizhangMessages.deviceReportSkipped(skipped)) }
        var kind = MarksNotice.Kind.ok
        if !result.failure.isEmpty {
            kind = .error
        } else if skipped > 0 || leftover > 0 {
            kind = .warn
        }
        say(kind, parts.joined(separator: "；"))
    }

    /// run 一次只做一件事；失败统一翻成人话显示。
    private func run(_ name: Work, _ body: (DeviceClient) async throws -> Void) async {
        guard let client = device, connected, !working else { return }
        work = name
        notice = nil
        defer { work = nil }
        do {
            try await body(client)
        } catch {
            // 连接已经被收走（意外断开时 `closed` 说过原因了，用户点了「断开」就更不必再说）：命令随之落空，不再补一句。
            if (error as? BleError)?.code == .disconnected, device !== client { return }
            say(.error, describeBleError(error))
        }
    }

    private func reload(_ client: DeviceClient) async throws {
        let listed = try await client.list()
        if let fresh = listed.info {
            var merged = fresh
            // 设备这一回没报编号（旧固件）时，沿用之前读到的。
            if merged.deviceID.isEmpty { merged.deviceID = info.deviceID }
            info = merged
        }
        records = listed.records
    }

    private func say(_ kind: MarksNotice.Kind, _ text: String) {
        notice = MarksNotice(kind, text)
    }
}
