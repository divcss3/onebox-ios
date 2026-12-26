import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

func windowsSnapshotJSON() -> JSONObject {
    var json = snapshotJSON()
    json["time"] = 1_700_000_000
    json["age"] = 1
    json.set("host.hostname", "DEV-PC")
    json.set("host.os", "windows")
    json.set("host.platform", "Windows 11 Pro")
    json.set("host.platform_version", "23H2")
    json.set("host.kernel", "10.0.22631")
    json.set("host.uptime", 7 * 3600 + 22 * 60)
    json.set("cpu.physical_cores", 8)
    json.set("cpu.logical_cores", 16)
    json.set("cpu.temperature", NSNull())
    json.set(
        "disk.partitions",
        [
            [
                "mount": "C:", "total": 100 * gib, "used": 40 * gib, "percent": 40,
            ] as JSONObject
        ])
    return json
}

func makeWindowsSnapshot(_ edit: (inout JSONObject) -> Void = { _ in }) throws -> Snapshot {
    var json = windowsSnapshotJSON()
    edit(&json)
    return try JSONDecoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: json))
}

let sampleWindowsSnapshot: Snapshot = {
    do { return try makeWindowsSnapshot() } catch { fatalError("Windows 样例读数解码失败：\(error)") }
}()

func makeWindowsChannel(
    listening: Bool = true, address: String = "0.0.0.0:18097", listenError: String = "", keySet: Bool = true
) -> WindowsChannel {
    WindowsChannel(listening: listening, address: address, listenError: listenError, keySet: keySet)
}

func makeWindowsStatus(
    online: Bool = true, name: String = "主力机", lastSeen: Int = 1_700_000_000, agentVersion: String = "0.1.0",
    mac: String = "AA:BB:CC:DD:EE:FF", macosOnline: Bool? = true, command: WindowsPowerCommand? = nil,
    channel: WindowsChannel = makeWindowsChannel(), snapshot: Snapshot? = sampleWindowsSnapshot
) -> WindowsStatus {
    WindowsStatus(
        online: online, name: name, lastSeen: lastSeen, agentVersion: agentVersion, mac: mac,
        macosOnline: macosOnline, command: command, channel: channel, snapshot: snapshot)
}

/// ScriptedWindowsAPI 是按剧本回答的 Windows 假接口：读取与电源、macOS 请求各自能停在半路，并记下调用。
@MainActor
final class ScriptedWindowsAPI: WindowsAPI, WindowsPowerAPI, WindowsMacosAPI {
    struct HistoryRequest: Equatable {
        let range: HistoryRange
        let since: Int?
    }

    var statusAnswer: Result<WindowsStatus, ApiError> = .success(makeWindowsStatus())
    var historyAnswer: (HistoryRange, Int?) -> Result<History, ApiError> = { range, _ in
        .success(makeHistory(range, now: monitorNow, count: 3, cpu: { Double(10 * ($0 + 1)) }))
    }
    var powerAnswer: (WindowsPowerAction) -> Result<WindowsPowerAccepted, ApiError> = { action in
        .success(
            WindowsPowerAccepted(action: action, id: action == .wake ? nil : "0123456789abcdef"))
    }
    var macosAnswer: (WindowsMacosAction) -> Result<WindowsMacosAccepted, ApiError> = { action in
        .success(WindowsMacosAccepted(action: action, id: "0123456789abcdef"))
    }

    let holdStatus = Hold()
    let holdHistory = Hold()
    let holdPower = Hold()
    let holdMacos = Hold()

    private(set) var statusCalls = 0
    private(set) var historyRequests: [HistoryRequest] = []
    private(set) var powerRequests: [WindowsPowerAction] = []
    private(set) var macosRequests: [WindowsMacosAction] = []

    func windowsSnapshot() async throws -> WindowsStatus {
        statusCalls += 1
        let answer = statusAnswer
        await holdStatus.wait()
        return try answer.get()
    }

    func windowsHistory(range: HistoryRange, since: Int?) async throws -> History {
        historyRequests.append(HistoryRequest(range: range, since: since))
        let answer = historyAnswer(range, since)
        await holdHistory.wait()
        return try answer.get()
    }

    func windowsPower(_ action: WindowsPowerAction) async throws -> WindowsPowerAccepted {
        powerRequests.append(action)
        let answer = powerAnswer(action)
        await holdPower.wait()
        return try answer.get()
    }

    func windowsMacos(_ action: WindowsMacosAction) async throws -> WindowsMacosAccepted {
        macosRequests.append(action)
        let answer = macosAnswer(action)
        await holdMacos.wait()
        return try answer.get()
    }
}
