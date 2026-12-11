import Foundation
import OneBoxCore
import OneBoxFixtures
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 「设备蓝牙」这一块的状态与上报流程。对面是假固件（按固件真实行为写的），经过真的切包、拼行与命令协议；
/// 云服务的接口是假的，所以「上报之后手机到底删了设备上的哪几条」可以一条条核对。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MarksDeviceModelTests {
    private struct Rig {
        let model: MarksDeviceModel
        let transport: FakeBluetoothTransport
        let firmware: FakeMarksFirmware
        let api: FakeMarksAPI
        let secrets: any SecretStore
        let clock: ManualClock
    }

    private struct FailingSecretStore: SecretStore {
        func read(_ key: String) throws -> String? { nil }
        func write(_ value: String, for key: String) throws { throw SecretStoreError.keychain(-25299) }
        func remove(_ key: String) throws {}
        func removeAll() throws {}
    }

    private let base = 1_796_695_200_000

    private func makeRig(
        records: [FakeMarksFirmware.Record] = [], capacity: Int = 100, stored: String? = "fixture-ble-token",
        secrets: (any SecretStore)? = nil
    ) -> Rig {
        let clock = ManualClock()
        let store: any SecretStore = secrets ?? InMemorySecretStore(stored.map { [BlePasscodeStore.key: $0] } ?? [:])
        let firmware = FakeMarksFirmware(capacity: capacity, records: records)
        let transport = FakeBluetoothTransport(firmware: firmware)
        let api = FakeMarksAPI()
        let model = MarksDeviceModel(
            services: deviceServices(transport, passcodes: store), api: api, clock: clock,
            linkOptions: BleLinkOptions(attempts: 3, retryDelay: .milliseconds(1500), chunkDelay: .zero),
            nowMs: { 1_796_695_200_000 })
        return Rig(model: model, transport: transport, firmware: firmware, api: api, secrets: store, clock: clock)
    }

    private func connectedRig(
        records: [FakeMarksFirmware.Record] = [], capacity: Int = 100
    ) async -> Rig {
        let rig = makeRig(records: records, capacity: capacity)
        await rig.model.connect()
        return rig
    }

    private func result(
        uploaded: Int, duplicated: Int = 0, ids: [Int], failure: String = ""
    ) -> Result<WeizhangReportResult, any Error> {
        .success(
            WeizhangReportResult(
                uploaded: uploaded, created: uploaded - duplicated, duplicated: duplicated, uploadedIDs: ids,
                failure: failure))
    }

    // MARK: 口令

    @Test("口令存在钥匙串里：下次打开直接用，不再摆出输入框")
    func passcodeIsRemembered() {
        let rig = makeRig()
        #expect(rig.model.passcode == "fixture-ble-token")
        #expect(!rig.model.showsPasscodeField)
        let fresh = makeRig(stored: nil)
        #expect(fresh.model.passcode.isEmpty)
        #expect(fresh.model.showsPasscodeField)
    }

    @Test("输入口令并保存：两端的空白去掉，存进钥匙串，输入框收起；空白的不能保存")
    func savingThePasscode() {
        let rig = makeRig(stored: nil)
        rig.model.draft = "   "
        #expect(!rig.model.canSavePasscode)
        rig.model.savePasscode()
        #expect(rig.model.passcode.isEmpty)
        rig.model.draft = "  fixture-ble-token \n"
        #expect(rig.model.canSavePasscode)
        rig.model.savePasscode()
        #expect(rig.model.passcode == "fixture-ble-token")
        #expect(rig.model.draft.isEmpty)
        #expect(!rig.model.showsPasscodeField)
        #expect(BlePasscodeStore(secrets: rig.secrets).read() == "fixture-ble-token")
        #expect(rig.model.notice == nil)
    }

    @Test("钥匙串写失败：这次打开里照样能用，但要明说下次要重新输入")
    func keychainWriteFailure() {
        let rig = makeRig(stored: nil, secrets: FailingSecretStore())
        rig.model.draft = "fixture-ble-token"
        rig.model.savePasscode()
        #expect(rig.model.passcode == "fixture-ble-token")
        #expect(rig.model.notice == MarksNotice(.warn, WeizhangMessages.devicePasscodeSaveFailed))
    }

    @Test("忘掉口令：钥匙串里清掉，输入框重新出现；更换口令只是临时摆出输入框")
    func forgetAndChange() {
        let rig = makeRig()
        rig.model.changingPasscode = true
        #expect(rig.model.showsPasscodeField)
        rig.model.draft = "another-token"
        rig.model.savePasscode()
        #expect(!rig.model.changingPasscode)
        #expect(BlePasscodeStore(secrets: rig.secrets).read() == "another-token")
        rig.model.forgetPasscode()
        #expect(rig.model.passcode.isEmpty)
        #expect(rig.model.showsPasscodeField)
        #expect(BlePasscodeStore(secrets: rig.secrets).read().isEmpty)
    }

    @Test("没有口令就不去连：不找设备")
    func noPasscodeNoConnection() async {
        let rig = makeRig(stored: nil)
        await rig.model.connect()
        #expect(rig.model.phase == .idle)
        #expect(rig.transport.pickCalls == 0)
    }

    // MARK: 连接

    @Test("连上：先对时再读列表，两条命令不多；列表新的在前，时间未知的写明")
    func connectSyncsAndReads() async {
        var records = deviceRecords(2)
        records.append(.init(id: 3, epochMs: 0))
        let rig = await connectedRig(records: records)
        #expect(rig.model.phase == .connected)
        #expect(rig.model.connected)
        #expect(rig.model.statusText == "已连接 Weizhang-C5")
        #expect(rig.firmware.commandLog == [#"{"cmd":"syncTime","epochMs":1796695200000}"#, #"{"cmd":"list"}"#])
        #expect(rig.model.rows.map(\.id) == [3, 2, 1])
        #expect(rig.model.rows.map(\.time) == ["时间未知", "2026-12-08 10:01:00", "2026-12-08 10:00:00"])
        #expect(rig.model.rows.map(\.unknown) == [true, false, false])
        #expect(rig.model.unknownCount == 1)
        #expect(rig.model.infoText == "设备 AA:BB:CC:DD:EE:FF · 共 3 / 100 条，1 条时间未知")
        #expect(rig.model.notice == nil)
    }

    @Test("设备没有时钟时按下的记录：对时之后补出时间")
    func connectFillsInUnknownTimes() async {
        let rig = makeRig(records: [.init(id: 1, epochMs: 0, uptimeAgoMs: 60_000)])
        rig.firmware.clockSynced = false
        await rig.model.connect()
        #expect(rig.model.rows.map(\.time) == ["2026-12-08 09:59:00"])
        #expect(rig.model.unknownCount == 0)
    }

    @Test("蓝牙口令不对：回到未连接，说明原因，并直接摆出更换口令的输入框")
    func wrongPasscodeOpensTheField() async {
        let rig = makeRig(stored: "wrong-token")
        await rig.model.connect()
        #expect(rig.model.phase == .idle)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleAuthFailed))
        #expect(rig.model.changingPasscode)
        #expect(rig.model.showsPasscodeField)
        #expect(rig.transport.disconnectCalls >= 1)
    }

    @Test("找不到设备：说明原因，回到未连接，口令不动")
    func deviceNotFound() async {
        let rig = makeRig()
        rig.transport.pickError = BleError(.connectFailed)
        await rig.model.connect()
        #expect(rig.model.phase == .idle)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleConnectFailed))
        #expect(!rig.model.changingPasscode)
        #expect(rig.model.passcode == "fixture-ble-token")
    }

    @Test("蓝牙没开或没授权：说清去哪里打开")
    func bluetoothUnavailable() async {
        let rig = makeRig()
        rig.transport.pickError = BleError(.adapterUnavailable)
        await rig.model.connect()
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleAdapterUnavailable))
    }

    @Test("连三次都不成：以「连不上设备」结束")
    func connectGivesUp() async {
        let rig = makeRig()
        rig.transport.establishFailures = Array(repeating: BleError(.connectFailed), count: 3)
        let connecting = Task { await rig.model.connect() }
        for _ in 0..<2 {
            #expect(await rig.clock.waitForSleepers())
            await rig.clock.advance(by: .milliseconds(1500))
        }
        await connecting.value
        #expect(rig.model.phase == .idle)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleConnectFailed))
    }

    @Test("点取消：停下，什么也不说，传输断开")
    func cancelWhileConnecting() async {
        let rig = makeRig()
        rig.transport.pickHangs = true
        let connecting = Task { await rig.model.connect() }
        #expect(await eventually { rig.transport.pickCalls == 1 })
        #expect(rig.model.phase == .connecting)
        #expect(rig.model.statusText == WeizhangMessages.deviceConnecting)
        rig.model.cancelConnect()
        await connecting.value
        #expect(rig.model.phase == .idle)
        #expect(rig.model.notice == nil)
        #expect(rig.transport.disconnectCalls >= 1)
        #expect(rig.model.statusText == WeizhangMessages.deviceNotConnected)
    }

    @Test("已经连着或正在连：再点连接什么也不做")
    func connectIsNotReentrant() async {
        let rig = await connectedRig()
        await rig.model.connect()
        #expect(rig.transport.pickCalls == 1)
    }

    @Test("主动断开：列表与提示清掉，传输断开，之后不会冒出「蓝牙已断开」")
    func disconnectIsQuiet() async {
        let rig = await connectedRig(records: deviceRecords(2))
        await rig.model.disconnect()
        #expect(rig.model.phase == .idle)
        #expect(rig.model.rows.isEmpty)
        #expect(rig.model.statusText == WeizhangMessages.deviceNotConnected)
        #expect(rig.transport.disconnectCalls >= 1)
        rig.transport.drop()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(rig.model.notice == nil)
    }

    @Test("弹层关了：连接过程中叫停、连着的断开，设备同一时刻只接一个连接")
    func shutdownReleasesTheDevice() async {
        let hanging = makeRig()
        hanging.transport.pickHangs = true
        let connecting = Task { await hanging.model.connect() }
        #expect(await eventually { hanging.transport.pickCalls == 1 })
        await hanging.model.shutdown()
        await connecting.value
        #expect(hanging.model.phase == .idle)

        let rig = await connectedRig()
        await rig.model.shutdown()
        #expect(rig.model.phase == .idle)
        #expect(rig.transport.disconnectCalls >= 1)
    }

    @Test("连上之后意外断开（设备重启、离得太远）：回到未连接，说明原因")
    func unexpectedDisconnect() async {
        let rig = await connectedRig(records: deviceRecords(1))
        rig.transport.drop()
        #expect(await eventually { rig.model.phase == .idle })
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.deviceLost))
    }

    @Test("命令在路上时断开：只说一次真正的原因，不再补「蓝牙已断开」；一次只做一件事")
    func disconnectDuringACommand() async {
        let rig = await connectedRig(records: deviceRecords(1))
        rig.transport.muted = true
        let refreshing = Task { await rig.model.refresh() }
        #expect(await eventually { rig.model.work == .refresh })
        #expect(rig.model.workText == WeizhangMessages.deviceRefreshing)
        // 做着一件事时，别的按钮不起作用。
        await rig.model.report()
        #expect(rig.api.calls.isEmpty)
        rig.transport.drop()
        await refreshing.value
        #expect(rig.model.phase == .idle)
        #expect(rig.model.work == nil)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.deviceLost))
    }

    @Test("没连上时点上报、刷新、清空都不起作用")
    func commandsNeedAConnection() async {
        let rig = makeRig(records: deviceRecords(1))
        await rig.model.report()
        await rig.model.refresh()
        await rig.model.clearDevice()
        await rig.model.remove(1)
        #expect(rig.api.calls.isEmpty)
        #expect(rig.firmware.commandLog.isEmpty)
        #expect(rig.model.notice == nil)
    }

    // MARK: 设备主动推的

    @Test("遥控器按下：新的一条马上出现在列表里；同一条再推一次不重复")
    func recordedEventAppears() async {
        let rig = await connectedRig(records: deviceRecords(1))
        rig.transport.press(epochMs: base + 120_000)
        #expect(await eventually { rig.model.rows.count == 2 })
        #expect(rig.model.rows.first?.time == "2026-12-08 10:02:00")
        rig.transport.notify([#"{"type":"event","event":"recorded","id":2,"epochMs":1796695320000,"source":"RF"}"#])
        try? await Task.sleep(for: .milliseconds(20))
        #expect(rig.model.rows.count == 2)
        // 之后刷新读到的与推来的是同一份。
        await rig.model.refresh()
        #expect(rig.model.rows.map(\.id) == [2, 1])
    }

    @Test("设备存满了：提示尽快上报或清空，设备描述里记着已满")
    func fullStorage() async {
        let rig = await connectedRig(records: deviceRecords(2), capacity: 2)
        rig.transport.press()
        #expect(await eventually { rig.model.notice != nil })
        #expect(rig.model.notice == MarksNotice(.warn, WeizhangMessages.deviceFull))
        #expect(rig.model.info.full)
    }

    // MARK: 上报

    @Test("上报：先报后删；报的是有时间的、从旧到新；删的是云服务收下的；全程不发 cloud 命令")
    func reportHappyPath() async {
        let rig = await connectedRig(records: deviceRecords(3))
        rig.api.reportResult = result(uploaded: 3, ids: [1, 2, 3])
        let deviceCountAtReport = Collector<Int>()
        rig.api.onReport = { deviceCountAtReport.append(rig.firmware.records.count) }
        let reportedNotices = CallCounter()
        rig.model.onReported = { reportedNotices.increment() }

        await rig.model.report()

        // 云服务收到请求的那一刻，设备上的记录一条都还在。
        #expect(deviceCountAtReport.values == [3])
        #expect(rig.api.reported.count == 1)
        #expect(rig.api.reported[0].deviceID == "AA:BB:CC:DD:EE:FF")
        #expect(rig.api.reported[0].records.map(\.recordId) == [1, 2, 3])
        #expect(rig.api.reported[0].records.map(\.epochMs) == [base, base + 60_000, base + 120_000])
        #expect(rig.api.reported[0].records.map(\.source) == ["RF", "RF", "RF"])
        #expect(rig.firmware.records.isEmpty)
        #expect(rig.firmware.commandLog.contains { $0.contains("cloud") } == false)
        #expect(rig.model.rows.isEmpty)
        #expect(reportedNotices.count == 1)
        #expect(rig.model.notice == MarksNotice(.ok, "已上报 3 条，已从设备删除 3 条"))
        #expect(rig.model.work == nil)
    }

    @Test("云端已有的也算：提示里写明，设备上照样删掉")
    func reportWithDuplicates() async {
        let rig = await connectedRig(records: deviceRecords(2))
        rig.api.reportResult = result(uploaded: 2, duplicated: 1, ids: [1, 2])
        await rig.model.report()
        #expect(rig.firmware.records.isEmpty)
        #expect(rig.model.notice == MarksNotice(.ok, "已上报 2 条（其中 1 条云端已有），已从设备删除 2 条"))
    }

    @Test("时间未知的不上报，留在设备上，并提示原因")
    func reportSkipsUnknownTimes() async {
        let rig = await connectedRig(records: [.init(id: 1, epochMs: base), .init(id: 2, epochMs: 0)])
        rig.api.reportResult = result(uploaded: 1, ids: [1])
        await rig.model.report()
        #expect(rig.api.reported[0].records.map(\.recordId) == [1])
        #expect(rig.firmware.records.map(\.id) == [2])
        #expect(
            rig.model.notice
                == MarksNotice(
                    .warn, "已上报 1 条，已从设备删除 1 条；另有 1 条时间未知没有上报，仍留在设备上（设备对过时之后再按的才有时间）"))
    }

    @Test("全都是时间未知：不调云服务，说明没有可报的")
    func reportAllUnknown() async {
        let rig = await connectedRig(records: [.init(id: 1, epochMs: 0), .init(id: 2, epochMs: 0)])
        await rig.model.report()
        #expect(rig.api.calls.isEmpty)
        #expect(rig.model.notice == MarksNotice(.warn, WeizhangMessages.deviceAllUnknown(2)))
        #expect(rig.firmware.records.count == 2)
    }

    @Test("设备上没有记录：不调云服务，只说没有记录")
    func reportEmpty() async {
        let rig = await connectedRig()
        await rig.model.report()
        #expect(rig.api.calls.isEmpty)
        #expect(rig.model.notice == MarksNotice(.ok, WeizhangMessages.deviceNoRecords))
    }

    @Test("云服务只收下了一部分：收下的删掉，后面的留在设备上，用错误色说明")
    func reportPartialFailure() async {
        let rig = await connectedRig(records: deviceRecords(3))
        rig.api.reportResult = result(uploaded: 1, ids: [1], failure: "连不上打点服务")
        await rig.model.report()
        #expect(rig.firmware.records.map(\.id) == [2, 3])
        #expect(
            rig.model.notice
                == MarksNotice(.error, "已上报 1 条，已从设备删除 1 条；后面的没报成：连不上打点服务，仍留在设备上"))
    }

    @Test("有没报成的，同时还有时间未知的：提示仍是错误色，两件事都写上")
    func reportFailureOutranksSkippedRecords() async {
        let rig = await connectedRig(records: [
            .init(id: 1, epochMs: base), .init(id: 2, epochMs: base + 60_000), .init(id: 3, epochMs: 0),
        ])
        rig.api.reportResult = result(uploaded: 1, ids: [1], failure: "连不上打点服务")
        await rig.model.report()
        #expect(rig.firmware.records.map(\.id) == [2, 3])
        #expect(
            rig.model.notice
                == MarksNotice(
                    .error,
                    "已上报 1 条，已从设备删除 1 条；后面的没报成：连不上打点服务，仍留在设备上；另有 1 条时间未知没有上报，仍留在设备上（设备对过时之后再按的才有时间）"
                ))
    }

    @Test("上报失败（云服务连不上）：设备上一条也没动，列表不变")
    func reportRequestFailure() async {
        let rig = await connectedRig(records: deviceRecords(3))
        rig.api.reportResult = .failure(ApiError(status: 502, message: "连不上打点服务，请稍后再试"))
        let reportedNotices = CallCounter()
        rig.model.onReported = { reportedNotices.increment() }
        await rig.model.report()
        #expect(rig.firmware.records.count == 3)
        #expect(rig.firmware.commandLog.filter { $0.contains(#""cmd":"delete""#) }.isEmpty)
        #expect(rig.model.notice == MarksNotice(.error, "连不上打点服务，请稍后再试"))
        #expect(reportedNotices.count == 0)
    }

    @Test("上报成功而从设备上删除失败：云端那份仍要刷新，提示说明再报一次即可（云端会去重）")
    func reportedButNotDeleted() async {
        let rig = await connectedRig(records: deviceRecords(2))
        rig.api.reportResult = result(uploaded: 2, ids: [1, 2])
        rig.firmware.failsWrites = true
        let reportedNotices = CallCounter()
        rig.model.onReported = { reportedNotices.increment() }
        await rig.model.report()
        #expect(rig.firmware.records.count == 2)
        #expect(reportedNotices.count == 1)
        #expect(
            rig.model.notice
                == MarksNotice(
                    .error,
                    WeizhangMessages.deviceUploadedNotDeleted(uploaded: 2, reason: WeizhangMessages.bleSaveFailed)))
    }

    @Test("设备没报自己的编号：无法上报，不调云服务")
    func reportWithoutADeviceID() async {
        let rig = makeRig(records: deviceRecords(1))
        rig.firmware.deviceID = ""
        await rig.model.connect()
        await rig.model.report()
        #expect(rig.api.calls.isEmpty)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleNoDeviceID))
    }

    @Test("设备这一回没报自己的编号（旧固件的回应里没有）：沿用之前读到的，照样能上报")
    func deviceIDSurvivesAReplyWithoutIt() async {
        let rig = await connectedRig(records: deviceRecords(1))
        #expect(rig.model.info.deviceID == "AA:BB:CC:DD:EE:FF")
        rig.firmware.deviceID = ""
        await rig.model.refresh()
        #expect(rig.model.info.deviceID == "AA:BB:CC:DD:EE:FF")
        rig.api.reportResult = result(uploaded: 1, ids: [1])
        await rig.model.report()
        #expect(rig.api.reported.first?.deviceID == "AA:BB:CC:DD:EE:FF")
    }

    @Test("一次最多报 100 条：多的留在设备上，提示再点一次继续")
    func reportIsCappedAtOneHundred() async {
        let rig = await connectedRig(records: deviceRecords(105), capacity: 200)
        rig.api.reportResult = result(uploaded: 100, ids: Array(1...100))
        await rig.model.report()
        #expect(rig.api.reported[0].records.count == 100)
        #expect(rig.api.reported[0].records.first?.recordId == 1)
        #expect(rig.api.reported[0].records.last?.recordId == 100)
        #expect(rig.firmware.records.map(\.id) == Array(101...105))
        // 100 个编号超过一条命令的上限，分三批删。
        #expect(rig.firmware.commandLog.filter { $0.contains(#""cmd":"delete""#) }.count == 3)
        #expect(
            rig.model.notice
                == MarksNotice(.warn, "已上报 100 条，已从设备删除 100 条；还有 5 条留在设备上，再点一次继续上报"))
    }

    // MARK: 刷新、删一条、清空

    @Test("刷新：以设备此刻的为准重新读")
    func refreshReadsAgain() async {
        let rig = await connectedRig(records: deviceRecords(1))
        // 设备上多了一条，但通知没有送到（比如刚好丢了）。
        _ = rig.firmware.press(epochMs: base + 60_000)
        #expect(rig.model.rows.count == 1)
        await rig.model.refresh()
        #expect(rig.model.rows.count == 2)
        #expect(rig.model.notice == nil)
    }

    @Test("从设备上删一条：不需要确认，删完重新读")
    func removeOneRecord() async {
        let rig = await connectedRig(records: deviceRecords(3))
        await rig.model.remove(2)
        #expect(rig.firmware.records.map(\.id) == [1, 3])
        #expect(rig.model.rows.map(\.id) == [3, 1])
        #expect(rig.firmware.commandLog.contains(#"{"cmd":"delete","ids":[2]}"#))
        #expect(rig.model.notice == nil)
        #expect(rig.model.work == nil)
    }

    @Test("清空设备只清到读到的最大编号：确认的这几秒里新按下的留着")
    func clearOnlyUpToTheNewestSeen() async {
        let rig = await connectedRig(records: deviceRecords(3))
        rig.model.confirmingClear = true
        // 页面没看见的一条：通知没送到。
        _ = rig.firmware.press(epochMs: base + 180_000)
        await rig.model.clearDevice()
        #expect(rig.firmware.commandLog.contains(#"{"cmd":"clear","upToId":3}"#))
        #expect(rig.firmware.records.map(\.id) == [4])
        #expect(rig.model.rows.map(\.id) == [4])
        #expect(rig.model.notice == MarksNotice(.ok, "已清空设备上的 3 条记录"))
        #expect(!rig.model.confirmingClear)
    }

    @Test("清空时设备写存储失败：说明原因，记录原样留着，确认态收起")
    func clearFailure() async {
        let rig = await connectedRig(records: deviceRecords(2))
        rig.firmware.failsWrites = true
        rig.model.confirmingClear = true
        await rig.model.clearDevice()
        #expect(rig.firmware.records.count == 2)
        #expect(rig.model.notice == MarksNotice(.error, WeizhangMessages.bleSaveFailed))
        #expect(!rig.model.confirmingClear)
    }
}
