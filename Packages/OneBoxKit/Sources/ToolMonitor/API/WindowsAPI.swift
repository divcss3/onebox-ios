import Foundation
import OneBoxCore

// Windows 主机的读取与电源协议：视图模型只依赖它们，测试里的假接口也只要实现这几个方法。
// 读取全部静默：页面自己就地写失败的原因，每秒弹一次提示只会是噪音。

/// WindowsAPI 是 Windows 主机状态的读取：最近上报（连同最近命令与端口状态）与历史曲线。
public protocol WindowsAPI: Sendable {
    func windowsSnapshot() async throws -> WindowsStatus
    /// windowsHistory 读一个范围的历史；`since` 是已有的最后一个点的时间（Unix 秒），给了就只回比它更新的点。
    func windowsHistory(range: HistoryRange, since: Int?) async throws -> History
}

/// WindowsPowerAPI 是 Windows 的电源请求：唤醒、关机、重启或睡眠。不静默：被拒绝的原因（不在线、没有 MAC）直接给用户看。
public protocol WindowsPowerAPI: Sendable {
    func windowsPower(_ action: WindowsPowerAction) async throws -> WindowsPowerAccepted
}

/// WindowsMacosAPI 是 Windows 主机上 macOS 虚拟机的启停请求。不静默：被拒绝的原因直接给用户看。
public protocol WindowsMacosAPI: Sendable {
    func windowsMacos(_ action: WindowsMacosAction) async throws -> WindowsMacosAccepted
}

extension LiveMonitorAPI: WindowsAPI {
    public func windowsSnapshot() async throws -> WindowsStatus {
        try await client.get("/monitor/windows/snapshot")
    }

    public func windowsHistory(range: HistoryRange, since: Int?) async throws -> History {
        var query = [URLQueryItem(name: "range", value: range.rawValue)]
        if let since { query.append(URLQueryItem(name: "since", value: String(since))) }
        return try await client.get("/monitor/windows/history", query: query)
    }
}

extension LiveMonitorAPI: WindowsPowerAPI {
    private struct Body: Encodable {
        let action: String
    }

    public func windowsPower(_ action: WindowsPowerAction) async throws -> WindowsPowerAccepted {
        try await client.post(
            "/monitor/windows/power", body: try .json(Body(action: action.rawValue)))
    }
}

extension LiveMonitorAPI: WindowsMacosAPI {
    private struct MacosBody: Encodable {
        let action: String
    }

    public func windowsMacos(_ action: WindowsMacosAction) async throws -> WindowsMacosAccepted {
        try await client.post(
            "/monitor/windows/macos", body: try .json(MacosBody(action: action.rawValue)))
    }
}
