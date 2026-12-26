import Foundation
import OneBoxCore

// 插座电量的读取协议：视图模型只依赖它，测试里的假接口也只要实现那几个方法。
// 读取全部静默：页面自己就地写失败的原因，每隔几秒弹一次提示只会是噪音。

/// MeterAPI 是智能插座电量的读取：状态、功率曲线与用电量。`device` 区分 Linux 与 Windows 两个插座。
public protocol MeterAPI: Sendable {
    func status(device: MeterDevice) async throws -> MeterStatus
    /// power 读功率曲线；`since` 是已有的最后一个点的时间（Unix 秒），给了就只回从那一分钟起的点，
    /// 那一分钟可能还没走完，所以服务器连它一起回。
    func power(since: Int?, device: MeterDevice) async throws -> PowerHistory
    /// usage 按日要说看哪个月（不说就是当月）；按月是整个保留窗口，没有「哪个月」可言，`month` 会被忽略。
    func usage(by: UsageBy, month: String?, device: MeterDevice) async throws -> Usage
}

/// LiveMeterAPI 走 `APIClient` 调后端。
public struct LiveMeterAPI: MeterAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func status(device: MeterDevice) async throws -> MeterStatus {
        try await client.get("/meter/status", query: deviceQuery(device))
    }

    public func power(since: Int?, device: MeterDevice) async throws -> PowerHistory {
        var query: [URLQueryItem] = []
        if let since { query.append(URLQueryItem(name: "since", value: String(since))) }
        query.append(contentsOf: deviceQuery(device))
        return try await client.get("/meter/power", query: query)
    }

    public func usage(by: UsageBy, month: String?, device: MeterDevice) async throws -> Usage {
        var query = [URLQueryItem(name: "by", value: by.rawValue)]
        if by == .day, let month { query.append(URLQueryItem(name: "month", value: month)) }
        query.append(contentsOf: deviceQuery(device))
        return try await client.get("/meter/usage", query: query)
    }

    /// deviceQuery 只给 Windows 带 `device=windows`：Linux 的地址保持原样，现有接口与测试都不受影响。
    private func deviceQuery(_ device: MeterDevice) -> [URLQueryItem] {
        device == .windows ? [URLQueryItem(name: "device", value: "windows")] : []
    }
}
