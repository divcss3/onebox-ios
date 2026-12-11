import Foundation
import OneBoxCore

/// PowerAPI 是重启与关机的请求。这是监控页里唯一会改动服务器的接口，所以失败要弹提示（见 `PowerViewModel`），不像读取那样静默。
public protocol PowerAPI: Sendable {
    /// requestPower 把请求交给服务器上的辅助服务；回来只说明「已发出」，不说明已经执行。
    func requestPower(_ action: PowerAction) async throws -> PowerRequested
}

extension LiveMonitorAPI: PowerAPI {
    private struct Body: Encodable {
        let action: String
    }

    public func requestPower(_ action: PowerAction) async throws -> PowerRequested {
        try await client.post("/monitor/power", body: try .json(Body(action: action.rawValue)))
    }
}
