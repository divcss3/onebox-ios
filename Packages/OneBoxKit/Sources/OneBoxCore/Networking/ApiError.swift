import Foundation

/// ApiError 是 API 调用的所有失败，不管原因是什么都用这一种类型，调用方只需处理它。
/// 调用方主动取消不是失败，仍然抛 `CancellationError`。
public struct ApiError: Error, Sendable, Equatable {
    /// status 是 HTTP 状态码；没收到响应（网络故障、超时）时为 0。
    public let status: Int
    /// code 是信封里的 code；信封里没有时取 HTTP 状态码。
    public let code: Int
    /// message 是给用户看的话：服务器信封里的原话优先，其余是 `Messages` 里的固定文案。
    public let message: String
    /// data 是失败的信封里随之而来的 data（比如指明哪个字段有问题）；没有就是 nil。
    public let data: JSONValue?

    public init(status: Int, code: Int? = nil, message: String, data: JSONValue? = nil) {
        self.status = status
        self.code = code ?? status
        self.message = message
        self.data = data
    }

    /// isNetwork 表示根本没连上服务器（离线、被拒绝、超时）。
    public var isNetwork: Bool { status == 0 }
}

extension ApiError: LocalizedError {
    /// errorDescription 让 `localizedDescription` 直接是服务器的话，系统弹窗与日志里不会变成一串英文。
    public var errorDescription: String? { message }
}

/// isGateRefusal 判断这个失败是不是门禁挡下的：没有有效的门禁令牌（没敲过门，或令牌过期了），连登录接口都进不去。
/// 登录接口自己校验失败也是 401，但话是另一句，不算。
public func isGateRefusal(_ error: (any Error)?) -> Bool {
    guard let error = error as? ApiError else { return false }
    return error.status == 401 && error.message == Messages.gateRefused
}

/// describeError 决定对用户怎么说明失败：`ApiError` 用服务器的原话，其他情况（比如 bug）用兜底文案，
/// 因为堆栈式的句子对用户没用，还可能泄露过多信息。
public func describeError(_ error: (any Error)?, fallback: String = Messages.fallbackFailure) -> String {
    guard let error = error as? ApiError else { return fallback }
    return error.message
}
