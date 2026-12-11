import Foundation
import OneBoxFixtures
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 设备的命令协议：命令带着蓝牙口令、回应没有序号所以一次只放一条在路上、超时与断线各有说法。
/// 对面是按固件真实行为写的假设备（`FakeMarksFirmware`），中间经过真的切包与拼行，没有碰真实的蓝牙。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DeviceClientTests {
    private func connected(
        records: [FakeMarksFirmware.Record] = [], clock: ManualClock = ManualClock(),
        passcode: String = "fixture-ble-token"
    ) async throws -> (client: DeviceClient, transport: FakeBluetoothTransport) {
        let transport = FakeBluetoothTransport(firmware: FakeMarksFirmware(records: records))
        let client = makeDeviceClient(transport, passcode: passcode, clock: clock)
        _ = try await client.connect()
        return (client, transport)
    }

    // MARK: 命令

    @Test("对时：设备记下时间，补出没对过时按下的记录的时间")
    func syncTimeFillsInUnknownTimes() async throws {
        let (client, transport) = try await connected(records: [.init(id: 1, epochMs: 0, uptimeAgoMs: 60_000)])
        transport.firmware.clockSynced = false
        try await client.syncTime(nowMs: 1_796_695_200_000)
        let listed = try await client.list()
        #expect(listed.records.map(\.epochMs) == [1_796_695_140_000])
        #expect(listed.info?.clockSynced == true)
    }

    @Test("读列表：设备的描述与全部记录，字段都对")
    func listsRecords() async throws {
        let (client, _) = try await connected(records: [
            .init(id: 7, epochMs: 1_796_695_200_000), .init(id: 8, epochMs: 0),
        ])
        let listed = try await client.list()
        #expect(
            listed.info
                == DeviceInfo(deviceID: "AA:BB:CC:DD:EE:FF", capacity: 100, count: 2, full: false, clockSynced: true))
        #expect(listed.records.map(\.id) == [7, 8])
        #expect(listed.records.map(\.timeKnown) == [true, false])
        #expect(listed.records.first?.source == "RF")
    }

    @Test("每条命令都带蓝牙口令，设备不记「这个连接已通过」")
    func everyCommandCarriesThePasscode() async throws {
        let (client, transport) = try await connected(records: deviceRecords(2))
        try await client.syncTime(nowMs: 1)
        _ = try await client.list()
        _ = try await client.deleteRecords([1])
        _ = try await client.clearUpTo(2)
        // 假设备对口令不对的命令回 AUTH_FAILED：四条都成功，说明四条都带对了口令。
        #expect(transport.firmware.commandLog.count == 4)
    }

    @Test("口令不对：设备回 AUTH_FAILED，翻成「蓝牙口令不对」")
    func wrongPasscode() async throws {
        let (client, _) = try await connected(passcode: "wrong-token")
        do {
            try await client.syncTime(nowMs: 1)
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .authFailed)
            #expect(error.message == WeizhangMessages.bleAuthFailed)
        }
    }

    @Test("按编号删：设备说删掉了几条；已经不在的不算")
    func deletesByID() async throws {
        let (client, transport) = try await connected(records: deviceRecords(3))
        #expect(try await client.deleteRecords([1, 3, 99]) == 2)
        #expect(transport.firmware.records.map(\.id) == [2])
    }

    @Test("一次最多 40 个编号：85 个自动分成 40、40、5 三批，删掉的条数加起来")
    func deleteIsBatchedByForty() async throws {
        let (client, transport) = try await connected(records: deviceRecords(85))
        #expect(try await client.deleteRecords(Array(1...85)) == 85)
        let batches = transport.firmware.commandLog.filter { $0.contains(#""cmd":"delete""#) }
        #expect(batches.count == 3)
        #expect(transport.firmware.records.isEmpty)
    }

    @Test("没有编号可删：一条命令也不发")
    func deletingNothingSendsNothing() async throws {
        let (client, transport) = try await connected(records: deviceRecords(2))
        #expect(try await client.deleteRecords([]) == 0)
        #expect(transport.firmware.commandLog.isEmpty)
    }

    @Test("清空只清到指定的编号：之后按下的更大的编号留着")
    func clearUpToKeepsNewerRecords() async throws {
        let (client, transport) = try await connected(records: deviceRecords(3))
        #expect(try await client.clearUpTo(2) == 2)
        #expect(transport.firmware.records.map(\.id) == [3])
    }

    @Test("设备写存储失败：翻成「设备写存储失败」，记录原样留着")
    func saveFailed() async throws {
        let (client, transport) = try await connected(records: deviceRecords(2))
        transport.firmware.failsWrites = true
        do {
            _ = try await client.deleteRecords([1])
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .saveFailed)
        }
        #expect(transport.firmware.records.count == 2)
    }

    @Test("设备回的错误代码对应到各自的说法；设备自己按键时报的（存储已满）不是命令的回应")
    func deviceErrorCodes() {
        #expect(BleErrorCode.deviceCode("AUTH_FAILED") == .authFailed)
        #expect(BleErrorCode.deviceCode("BAD_CMD") == .badCommand)
        #expect(BleErrorCode.deviceCode("NOT_FOUND") == .notFound)
        #expect(BleErrorCode.deviceCode("SAVE_FAILED") == .saveFailed)
        #expect(BleErrorCode.deviceCode("FULL") == nil)
    }

    // MARK: 排队、超时与断线

    @Test("同时发出的几条命令排队：一次只有一条在路上，各拿各的回应")
    func commandsAreQueued() async throws {
        let (client, transport) = try await connected(records: deviceRecords(3))
        // 主 actor 上的任务按创建的先后开始，所以排队的先后是确定的。
        let listed = Task { try await client.list() }
        let removed = Task { try await client.deleteRecords([1]) }
        let cleared = Task { try await client.clearUpTo(2) }
        let list = try await listed.value
        let removedCount = try await removed.value
        let clearedCount = try await cleared.value
        #expect(list.records.count == 3)
        #expect(removedCount == 1)
        #expect(clearedCount == 1)
        let order = transport.firmware.commandLog.compactMap { line in
            ["list", "delete", "clear"].first { line.contains(#""cmd":"\#($0)""#) }
        }
        #expect(order == ["list", "delete", "clear"])
    }

    @Test("设备不回应：8 秒后以「设备没有回应」结束，之后的命令照常可用")
    func timesOut() async throws {
        let clock = ManualClock()
        let (client, transport) = try await connected(records: deviceRecords(1), clock: clock)
        transport.muted = true
        let waiting = Task { try await client.syncTime(nowMs: 1) }
        #expect(await clock.waitForSleepers())
        await clock.advance(by: .seconds(8))
        do {
            try await waiting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .timeout)
        }
        transport.muted = false
        #expect(try await client.list().records.count == 1)
    }

    @Test("读列表的时限放宽到 20 秒：记录多时设备要一条条发")
    func listHasALongerTimeout() async throws {
        let clock = ManualClock()
        let (client, transport) = try await connected(clock: clock)
        transport.muted = true
        let waiting = Task { try await client.list() }
        #expect(await clock.waitForSleepers())
        await clock.advance(by: .seconds(19))
        // 8 秒的一般时限已过，列表还在等。
        #expect(clock.sleeperCount == 1)
        await clock.advance(by: .seconds(1))
        do {
            _ = try await waiting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .timeout)
        }
    }

    @Test("等回应时连接断了：以「蓝牙已断开」结束，通知上层一次")
    func disconnectWhileWaiting() async throws {
        let (client, transport) = try await connected()
        let closed = CallCounter()
        client.onClose = { closed.increment() }
        transport.muted = true
        let waiting = Task { try await client.syncTime(nowMs: 1) }
        #expect(await eventually { transport.writes.count > 0 })
        transport.drop()
        do {
            try await waiting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .disconnected)
        }
        #expect(await eventually { closed.count == 1 })
        #expect(!client.isConnected)
    }

    @Test("主动关闭：挂着的命令立刻以「蓝牙已断开」结束，不算意外断开")
    func closeFailsPendingCommands() async throws {
        let (client, transport) = try await connected()
        let closed = CallCounter()
        client.onClose = { closed.increment() }
        transport.muted = true
        let waiting = Task { try await client.list() }
        #expect(await eventually { transport.writes.count > 0 })
        await client.close()
        do {
            _ = try await waiting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .disconnected)
        }
        #expect(closed.count == 0)
        // 关闭之后再发命令，一条也不会发出去。
        let sent = transport.writes.count
        do {
            try await client.syncTime(nowMs: 1)
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .disconnected)
        }
        #expect(transport.writes.count == sent)
    }

    // MARK: 设备主动推的

    @Test("设备主动推的消息（按键事件、存储已满）从 onMessage 出来，不被某条命令吞掉")
    func pushedMessagesAreDelivered() async throws {
        let (client, transport) = try await connected(records: deviceRecords(1))
        let seen = Collector<String>()
        client.onMessage = { seen.append($0.type + ":" + ($0.event ?? $0.code ?? "")) }
        transport.press(epochMs: 1_796_695_260_000)
        #expect(await eventually { seen.values.contains("event:recorded") })
        transport.firmware.capacity = 1
        transport.press()
        #expect(await eventually { seen.values.contains("error:FULL") })
    }

    @Test("一行不是 JSON（乱码、半行）：忽略，不影响后面的命令")
    func garbageLinesAreIgnored() async throws {
        let (client, transport) = try await connected(records: deviceRecords(1))
        transport.notify(["not json at all", #"{"no":"type"}"#])
        #expect(try await client.list().records.count == 1)
    }

    @Test("设备的消息按字段挑着读：类型不对的字段当作没有，布尔不会被当成数字")
    func messageParsingIsTolerant() {
        let message = DeviceMessage(
            line: #"{"type":"record","id":"7","epochMs":true,"source":5,"removed":2.0,"full":1}"#)
        #expect(message?.type == "record")
        #expect(message?.id == nil)
        #expect(message?.epochMs == 0)
        #expect(message?.source == "")
        #expect(message?.removed == 2)
        #expect(message?.info.full == false)
        #expect(DeviceMessage(line: "[1,2]") == nil)
        #expect(DeviceMessage(line: #"{"type":3}"#) == nil)
    }
}
