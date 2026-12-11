import Foundation
import OneBoxCore

// 机箱温湿度的读取协议：视图模型只依赖它，测试里的假接口也只要实现这一个方法。
// 读取静默：页面自己就地写失败的原因，每隔十几秒弹一次提示只会是噪音。

/// CaseAPI 是机箱温湿度的读取。
public protocol CaseAPI: Sendable {
    /// caseHistory 读一个范围的曲线，连同传感器此刻的状态与最新读数。
    func caseHistory(range: CaseRange) async throws -> CaseHistory
}

extension LiveMonitorAPI: CaseAPI {
    public func caseHistory(range: CaseRange) async throws -> CaseHistory {
        try await client.get("/monitor/case", query: [URLQueryItem(name: "range", value: range.rawValue)])
    }
}
