import Foundation
import OneBoxFixtures
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 蓝牙链路：连接（找设备加重试）、分包写、拼行、断开。传输是假的，时间是手动时钟，所以重试与超时都在毫秒内确定地测完。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BleLinkTests {
    @Test("连上了：返回设备的名字，找设备与连接各一次")
    func connects() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        #expect(try await link.connect() == "Weizhang-C5")
        #expect(link.isConnected)
        #expect(transport.pickCalls == 1)
        #expect(transport.establishCalls == 1)
        #expect(transport.disconnectCalls == 0)
    }

    @Test("头两次连不上、第三次连上了：每次失败后先断开再等一会儿重试")
    func retriesTheConnection() async throws {
        let transport = FakeBluetoothTransport()
        transport.establishFailures = [BleError(.connectFailed), BleError(.connectFailed)]
        let clock = ManualClock()
        let link = makeLink(transport, clock: clock)
        let connecting = Task { try await link.connect() }
        // 第一次失败之后在等重试间隔；推进时钟，才有第二次。
        #expect(await clock.waitForSleepers())
        await clock.advance(by: .milliseconds(1500))
        #expect(await clock.waitForSleepers())
        await clock.advance(by: .milliseconds(1500))
        #expect(try await connecting.value == "Weizhang-C5")
        #expect(transport.establishCalls == 3)
        // 超时的连接请求有时过后才真正连上，会占住设备：每次失败都要先断开。
        #expect(transport.disconnectCalls == 2)
        #expect(link.isConnected)
    }

    @Test("三次都连不上：以「连不上设备」结束，收拾干净，不再是连着的")
    func givesUpAfterTheLastAttempt() async {
        let transport = FakeBluetoothTransport()
        transport.establishFailures = Array(repeating: BleError(.connectFailed), count: 3)
        let clock = ManualClock()
        let link = makeLink(transport, clock: clock)
        let connecting = Task { try await link.connect() }
        for _ in 0..<2 {
            #expect(await clock.waitForSleepers())
            await clock.advance(by: .milliseconds(1500))
        }
        do {
            _ = try await connecting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .connectFailed)
            #expect(error.message == WeizhangMessages.bleConnectFailed)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        #expect(transport.establishCalls == 3)
        #expect(!link.isConnected)
        // 最后一次失败之后不再等，也不再多试。
        #expect(clock.sleeperCount == 0)
    }

    @Test("设备上没有这个服务（不是违章打点）：不重试，直接说明")
    func notOurDeviceIsNotRetried() async {
        let transport = FakeBluetoothTransport()
        transport.establishFailures = [BleError(.notOurDevice)]
        let link = makeLink(transport)
        do {
            _ = try await link.connect()
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .notOurDevice)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        #expect(transport.establishCalls == 1)
    }

    @Test("找不到设备或蓝牙不能用：原样抛出，不去连接")
    func pickFailuresPassThrough() async {
        let transport = FakeBluetoothTransport()
        transport.pickError = BleError(.adapterUnavailable)
        let link = makeLink(transport)
        do {
            _ = try await link.connect()
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .adapterUnavailable)
            #expect(error.message == WeizhangMessages.bleAdapterUnavailable)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        #expect(transport.establishCalls == 0)
        #expect(transport.disconnectCalls == 1)
    }

    @Test("找设备时被取消：以「取消」结束，不当成连接失败")
    func cancellationWhileScanning() async {
        let transport = FakeBluetoothTransport()
        transport.pickHangs = true
        let link = makeLink(transport)
        let connecting = Task { try await link.connect() }
        #expect(await eventually { transport.pickCalls == 1 })
        connecting.cancel()
        do {
            _ = try await connecting.value
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .cancelled)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        #expect(!link.isConnected)
    }

    @Test("已经连着时再连：说明蓝牙已经连着了，不重复连")
    func connectingTwiceIsRefused() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        _ = try await link.connect()
        do {
            _ = try await link.connect()
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.message == WeizhangMessages.bleAlreadyConnected)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        #expect(transport.pickCalls == 1)
    }

    // MARK: 写

    @Test("一整行按 20 字节一包写出去，最后一包是余下的")
    func writesInChunksOfTwenty() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        _ = try await link.connect()
        let text = String(repeating: "a", count: 45) + "\n"
        try await link.send(text)
        #expect(transport.writes.map(\.count) == [20, 20, 6])
        #expect(transport.writes.reduce(Data(), +) == Data(text.utf8))
    }

    @Test("汉字照样按字节切：每包不超过 20 字节，拼回去与原文一致")
    func chunksCountBytesNotCharacters() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        _ = try await link.connect()
        let text = String(repeating: "违章打点", count: 6) + "\n"
        try await link.send(text)
        #expect(transport.writes.allSatisfy { $0.count <= 20 })
        #expect(transport.writes.reduce(Data(), +) == Data(text.utf8))
    }

    @Test("两包之间隔一会儿：写得太快，固件会丢包")
    func waitsBetweenChunks() async throws {
        let transport = FakeBluetoothTransport()
        let clock = ManualClock()
        let link = BleLink(
            transport: transport, options: BleLinkOptions(chunkDelay: .milliseconds(30)), clock: clock)
        _ = try await link.connect()
        let sending = Task { try await link.send(String(repeating: "a", count: 45)) }
        // 三包，两个间隔；最后一包之后不再等。
        for expected in 1...2 {
            #expect(await clock.waitForSleepers())
            #expect(transport.writes.count == expected)
            await clock.advance(by: .milliseconds(30))
        }
        try await sending.value
        #expect(transport.writes.count == 3)
        #expect(clock.sleeperCount == 0)
    }

    @Test("写失败：翻成「蓝牙发送失败」")
    func writeFailure() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        _ = try await link.connect()
        transport.writeError = BleError(.writeFailed)
        do {
            try await link.send("x\n")
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .writeFailed)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }

    @Test("没连上就写：说蓝牙已断开")
    func sendWithoutConnection() async {
        let link = makeLink(FakeBluetoothTransport())
        do {
            try await link.send("x\n")
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .disconnected)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
    }

    // MARK: 读与断开

    @Test("设备的通知拼成整行交给上层")
    func deliversWholeLines() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        let lines = Collector<String>()
        link.onLine = { lines.append($0) }
        _ = try await link.connect()
        transport.notify([#"{"type":"info","deviceId":"AA"}"#, #"{"type":"listEnd","count":0}"#])
        #expect(await eventually { lines.count == 2 })
        #expect(lines.values == [#"{"type":"info","deviceId":"AA"}"#, #"{"type":"listEnd","count":0}"#])
    }

    @Test("连上之后意外断开：通知上层一次，之后写就是「蓝牙已断开」")
    func unexpectedDisconnect() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        let closed = CallCounter()
        link.onClose = { closed.increment() }
        _ = try await link.connect()
        transport.drop()
        #expect(await eventually { closed.count == 1 })
        #expect(!link.isConnected)
        do {
            try await link.send("x\n")
            Issue.record("应当抛出错误")
        } catch let error as BleError {
            #expect(error.code == .disconnected)
        } catch {
            Issue.record("意外的错误：\(error)")
        }
        // 再来一次断开的事件也不会重复通知。
        transport.drop()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(closed.count == 1)
    }

    @Test("主动关闭：断开传输，不当成意外断开")
    func closingIsNotAnUnexpectedDisconnect() async throws {
        let transport = FakeBluetoothTransport()
        let link = makeLink(transport)
        let closed = CallCounter()
        link.onClose = { closed.increment() }
        _ = try await link.connect()
        await link.close()
        transport.drop()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(closed.count == 0)
        #expect(!link.isConnected)
        #expect(transport.disconnectCalls == 1)
    }
}
