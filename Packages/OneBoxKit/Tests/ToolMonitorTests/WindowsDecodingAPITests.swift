import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// Windows 主机与 Windows 电源的夹具解码，逐项对应 Web 的 `WindowsMonitor`、`WindowsPower` 测试里的数据。
struct WindowsDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func status(_ name: String) throws -> WindowsStatus {
        try Fixture.decode(Envelope<WindowsStatus>.self, from: "monitor/\(name)").data
    }

    @Test("在线上报：主机、状态、端口、mac、程序版本与最后一份读数都解出来")
    func onlineStatus() throws {
        let status = try status("windows-status.json")
        #expect(status.online)
        #expect(status.name == "主力机")
        #expect(status.lastSeen == 1_796_695_200)
        #expect(status.agentVersion == "0.1.0")
        #expect(status.mac == "AA:BB:CC:DD:EE:FF")
        #expect(status.macosOnline == true)
        #expect(status.command == nil)
        #expect(status.channel == makeWindowsChannel())
        let snapshot = try #require(status.snapshot)
        #expect(snapshot.host.hostname == "DEV-PC")
        #expect(snapshot.host.platform == "Windows 11 Pro")
        #expect(snapshot.host.platformVersion == "23H2")
        #expect(snapshot.host.kernel == "10.0.22631")
        #expect(snapshot.host.uptime == 7 * 3600 + 22 * 60)
        #expect(snapshot.cpu.temperature == nil)
        #expect(snapshot.disk.partitions.first?.mount == "C:")
    }

    @Test("离线时仍带最后一份读数，age 是它有多旧")
    func offlineStatus() throws {
        let status = try status("windows-status-offline.json")
        #expect(!status.online)
        #expect(status.lastSeen == 1_796_695_075)
        #expect(status.snapshot?.age == 125)
        #expect(status.snapshot?.time == 1_796_695_075)
    }

    @Test("从未上报：snapshot 是 JSON 的 null，通道没打开但密钥已设置")
    func neverStatus() throws {
        let status = try status("windows-status-never.json")
        #expect(!status.online)
        #expect(status.lastSeen == 0)
        #expect(status.snapshot == nil)
        #expect(status.agentVersion.isEmpty)
        #expect(status.mac.isEmpty)
        #expect(status.macosOnline == nil)
        #expect(!status.channel.listening)
        #expect(status.channel.keySet)
    }

    @Test("待领取的命令：动作、状态、请求时间都解出来，delivered_at 缺省是 nil")
    func pendingCommand() throws {
        let status = try status("windows-status-pending.json")
        let command = try #require(status.command)
        #expect(command.id == "0123456789abcdef")
        #expect(command.action == .shutdown)
        #expect(command.state == .pending)
        #expect(command.requestedAt == 1_796_695_200)
        #expect(command.deliveredAt == nil)
    }

    @Test("已递出的命令带有 delivered_at")
    func deliveredCommand() throws {
        let command = try JSONDecoder().decode(
            WindowsPowerCommand.self,
            from: Data(
                #"{"id":"a","action":"reboot","state":"delivered","requested_at":100,"delivered_at":101}"#.utf8))
        #expect(command.action == .reboot)
        #expect(command.state == .delivered)
        #expect(command.deliveredAt == 101)
    }

    @Test("电源回复：wake 没有编号，重启与关机带命令编号", arguments: ["wake", "reboot", "shutdown"])
    func powerAccepted(action: String) throws {
        let reply = try Fixture.decode(
            Envelope<WindowsPowerAccepted>.self, from: "monitor/windows-power-\(action).json"
        ).data
        #expect(reply.action.rawValue == action)
        if action == "wake" {
            #expect(reply.id == nil)
        } else {
            #expect(reply.id?.isEmpty == false)
        }
    }

    @Test("睡眠、macOS 启停命令与已递出的命令都能解出来")
    func newCommandActions() throws {
        let sleep = try JSONDecoder().decode(
            WindowsPowerCommand.self,
            from: Data(#"{"id":"a","action":"sleep","state":"pending","requested_at":100}"#.utf8))
        #expect(sleep.action == .sleep)
        let start = try JSONDecoder().decode(
            WindowsPowerCommand.self,
            from: Data(#"{"id":"b","action":"macos-start","state":"pending","requested_at":100}"#.utf8))
        #expect(start.action == .macosStart)
        let stop = try JSONDecoder().decode(
            WindowsPowerCommand.self,
            from: Data(
                #"{"id":"c","action":"macos-stop","state":"delivered","requested_at":100,"delivered_at":101}"#.utf8))
        #expect(stop.action == .macosStop)
        #expect(stop.deliveredAt == 101)
    }

    @Test("不认识的命令动作解不出来：不替服务器编一个")
    func unknownCommandActionFails() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(
                WindowsPowerCommand.self,
                from: Data(#"{"id":"a","action":"explode","state":"pending","requested_at":100}"#.utf8))
        }
    }

    @Test("macOS 探测结果缺失或为 null 时解成 nil，真假仍分得清")
    func macosOnlineMissingOrNull() throws {
        let base =
            #"{"online":true,"name":"主力机","last_seen":0,"agent_version":"","mac":"","command":null,"channel":{"listening":false,"address":"","listen_error":"","key_set":false},"snapshot":null"#
        let missing = try JSONDecoder().decode(WindowsStatus.self, from: Data((base + "}").utf8))
        #expect(missing.macosOnline == nil)
        let null = try JSONDecoder().decode(WindowsStatus.self, from: Data((base + #","macos_online":null}"#).utf8))
        #expect(null.macosOnline == nil)
        let online = try JSONDecoder().decode(WindowsStatus.self, from: Data((base + #","macos_online":true}"#).utf8))
        #expect(online.macosOnline == true)
        let offline = try JSONDecoder().decode(WindowsStatus.self, from: Data((base + #","macos_online":false}"#).utf8))
        #expect(offline.macosOnline == false)
    }
}

/// Windows 主机接口与 Windows 电源接口的路径、方法与请求体，与 Web 的 `api.ts` 一致。
struct WindowsAPITests {
    @Test("读 Windows 状态走 GET /api/monitor/windows/snapshot，不带查询串")
    func readsTheStatus() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/windows/snapshot",
            .bytes(try Fixture.data("monitor/windows-status.json"), contentType: "application/json"))
        let status = try await LiveMonitorAPI(client: h.api).windowsSnapshot()
        #expect(status.online)
        #expect(status.snapshot?.host.hostname == "DEV-PC")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/monitor/windows/snapshot")
        #expect(sent.query == nil)
    }

    @Test("整段读 Windows 历史只带范围", arguments: HistoryRange.allCases)
    func readsWholeHistory(range: HistoryRange) async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/windows/history",
            .ok(["range": .string(range.rawValue), "step": 1, "now": 1000, "points": []]))
        let history = try await LiveMonitorAPI(client: h.api).windowsHistory(range: range, since: nil)
        #expect(history.range == range.rawValue)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/monitor/windows/history")
        #expect(sent.query == "range=\(range.rawValue)")
    }

    @Test("增量读 Windows 历史再带 since：已有的最后一个点的时间")
    func readsHistoryIncrement() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/monitor/windows/history", .ok(["range": "1h", "step": 10, "now": 2000, "points": []]))
        _ = try await LiveMonitorAPI(client: h.api).windowsHistory(range: .hour, since: 1990)
        #expect(try #require(h.transport.lastRequest).query == "range=1h&since=1990")
    }

    @Test("Windows 电源操作走 POST /api/monitor/windows/power，请求体是 {action}", arguments: WindowsPowerAction.allCases)
    func postsWindowsPower(action: WindowsPowerAction) async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/monitor/windows/power", .ok(["action": .string(action.rawValue)]))
        let reply = try await LiveMonitorAPI(client: h.api).windowsPower(action)
        #expect(reply.action == action)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/monitor/windows/power")
        let body = try #require(sent.body)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["action": action.rawValue])
    }

    @Test("macOS 启动与关机走 POST /api/monitor/windows/macos，请求体是 {action}", arguments: WindowsMacosAction.allCases)
    func postsWindowsMacos(action: WindowsMacosAction) async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/monitor/windows/macos",
            .ok(["action": .string(action.rawValue), "id": "0123456789abcdef"]))
        let reply = try await LiveMonitorAPI(client: h.api).windowsMacos(action)
        #expect(reply.action == action)
        #expect(reply.id == "0123456789abcdef")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.path == "/api/monitor/windows/macos")
        let body = try #require(sent.body)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["action": action.rawValue])
    }

    @Test("Windows 电源被拒绝时抛服务器的原话，由界面弹出")
    func powerRefusalCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/monitor/windows/power",
            .apiFailure(status: 409, message: "Windows 不在线，只能尝试网络唤醒"))
        do {
            _ = try await LiveMonitorAPI(client: h.api).windowsPower(.reboot)
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 409)
            #expect(error.message == "Windows 不在线，只能尝试网络唤醒")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
