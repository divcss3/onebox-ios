import Foundation
import OneBoxCore
import OneBoxFixtures
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// FakeBluetoothTransport 把 `FakeMarksFirmware`（按固件真实行为写的假设备）接到传输这一层：
/// 手机写的字节交给假设备，假设备的通知变成传输事件；再加几个造故障的开关。任何测试都没有碰真实的蓝牙。
@MainActor
final class FakeBluetoothTransport: BluetoothTransport {
    let events: AsyncStream<BluetoothEvent>
    let firmware: FakeMarksFirmware

    private let sink: AsyncStream<BluetoothEvent>.Continuation

    /// pickError 不为空时，找设备就失败；`pickHangs` 为真时一直找下去（直到被取消）。
    var pickError: BleError?
    var pickHangs = false
    var deviceName = "Weizhang-C5"
    /// establishFailures 是接下来几次连接要依次抛的错；用完了就连得上。
    var establishFailures: [BleError] = []
    /// writeError 不为空时，每次写都失败。
    var writeError: BleError?
    /// muted 为真时设备收下字节却不回应（造超时）。
    var muted = false

    private(set) var pickCalls = 0
    private(set) var establishCalls = 0
    private(set) var disconnectCalls = 0
    private(set) var writes: [Data] = []
    private(set) var connected = false

    init(firmware: FakeMarksFirmware = FakeMarksFirmware()) {
        self.firmware = firmware
        let made = AsyncStream<BluetoothEvent>.makeStream()
        events = made.stream
        sink = made.continuation
    }

    func pick(timeout: Duration) async throws -> String {
        pickCalls += 1
        if pickHangs { try await Task.sleep(for: .seconds(3600)) }
        if let pickError { throw pickError }
        return deviceName
    }

    func establish(timeout: Duration) async throws {
        establishCalls += 1
        if !establishFailures.isEmpty { throw establishFailures.removeFirst() }
        connected = true
    }

    func write(_ chunk: Data) async throws {
        writes.append(chunk)
        if let writeError { throw writeError }
        guard connected else { throw BleError(.disconnected) }
        guard !muted else { return }
        for notification in firmware.receive(chunk) { sink.yield(.data(notification)) }
    }

    func disconnect() async {
        disconnectCalls += 1
        connected = false
    }

    /// drop 是连接意外断开（设备重启、离得太远）。
    func drop() {
        connected = false
        sink.yield(.disconnected)
    }

    /// notify 让设备主动推几行（比如按键事件）。
    func notify(_ lines: [String]) {
        for notification in FakeMarksFirmware.notifications(for: lines) { sink.yield(.data(notification)) }
    }

    /// press 是遥控器被按下：设备存下记录并把事件推上来。
    func press(epochMs: Int? = nil) {
        for notification in firmware.press(epochMs: epochMs) { sink.yield(.data(notification)) }
    }
}

/// 测试里等待与超时都用手动时钟，不真睡。
@MainActor
func makeLink(_ transport: FakeBluetoothTransport, clock: ManualClock = ManualClock(), attempts: Int = 3) -> BleLink {
    BleLink(
        transport: transport,
        options: BleLinkOptions(attempts: attempts, retryDelay: .milliseconds(1500), chunkDelay: .zero), clock: clock)
}

@MainActor
func makeDeviceClient(
    _ transport: FakeBluetoothTransport, passcode: String = "fixture-ble-token", clock: ManualClock = ManualClock()
) -> DeviceClient {
    DeviceClient(link: makeLink(transport, clock: clock), passcode: passcode, clock: clock)
}

/// deviceRecords 造设备上的几条记录：编号从 `first` 起，时间从 `base` 起每条晚一分钟。
func deviceRecords(_ count: Int, first: Int = 1, base: Int = 1_796_695_200_000) -> [FakeMarksFirmware.Record] {
    (0..<count).map { FakeMarksFirmware.Record(id: first + $0, epochMs: base + $0 * 60_000) }
}

/// FakeMarksAPI 是「打点记录」的假接口：每个调用的结果由测试摆好，调用记在 `calls` 里，闸门让请求停在半路。
@MainActor
final class FakeMarksAPI: WeizhangMarksAPI {
    var listResults: [Result<WeizhangMarkList, any Error>] = []
    var removeError: (any Error)?
    var clearResult: Result<Int, any Error> = .success(0)
    var reportResult: Result<WeizhangReportResult, any Error> = .success(
        WeizhangReportResult(uploaded: 0, created: 0, duplicated: 0, uploadedIDs: []))
    /// onReport 在上报调用进来的那一刻被调用：测试用它看「那一刻设备上发生了什么」。
    var onReport: (@MainActor () -> Void)?
    let listHold = Hold()
    let clearHold = Hold()

    private(set) var calls: [String] = []
    private(set) var reported: [(deviceID: String, records: [WeizhangReportRecord])] = []

    func marks() async throws -> WeizhangMarkList {
        calls.append("marks")
        await listHold.wait()
        guard !listResults.isEmpty else { return WeizhangMarkList(records: []) }
        return try listResults.removeFirst().get()
    }

    func removeMark(id: Int) async throws {
        calls.append("remove \(id)")
        if let removeError { throw removeError }
    }

    func clearMarks(upTo: Int) async throws -> Int {
        calls.append("clear \(upTo)")
        await clearHold.wait()
        return try clearResult.get()
    }

    func reportMarks(deviceID: String, records: [WeizhangReportRecord]) async throws -> WeizhangReportResult {
        calls.append("report")
        reported.append((deviceID, records))
        onReport?()
        return try reportResult.get()
    }
}

func sampleMark(_ id: Int, epochMs: Int = 1_796_695_200_000) -> WeizhangMark {
    WeizhangMark(
        id: id, deviceId: "AA:BB:CC:DD:EE:FF", recordId: id + 80, epochMs: epochMs, uploadedAt: 1_796_700_000_000)
}

/// deviceServices 是造「设备能力」的捷径：每次连接得到同一个假传输（造故障的开关在它上面）。
@MainActor
func deviceServices(_ transport: FakeBluetoothTransport, passcodes: any SecretStore = InMemorySecretStore())
    -> WeizhangDeviceServices
{
    WeizhangDeviceServices(makeTransport: { transport }, passcodes: passcodes)
}
