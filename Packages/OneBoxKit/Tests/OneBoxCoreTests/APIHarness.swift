import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

/// failureOf 执行一个必定失败的调用，返回它失败时的 `ApiError`；没失败或抛的是别的错误都记为测试失败。
func failureOf<Value>(
    sourceLocation: SourceLocation = #_sourceLocation, _ call: @Sendable () async throws -> Value
) async -> ApiError {
    do {
        _ = try await call()
        Issue.record("本该失败，调用却成功了", sourceLocation: sourceLocation)
    } catch let error as ApiError {
        return error
    } catch {
        Issue.record("抛出的不是 ApiError：\(error)", sourceLocation: sourceLocation)
    }
    return ApiError(status: -1, message: "（测试没有拿到 ApiError）")
}

/// Item 是请求测试里用的最小模型；按约定显式写 CodingKeys，不依赖键名转换策略。
struct Item: Codable, Sendable, Equatable {
    let id: Int
    let displayName: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
    }
}
