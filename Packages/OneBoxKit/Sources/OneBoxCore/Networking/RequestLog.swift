import Foundation
import OSLog

/// RequestLogEntry 是一次请求在日志里留下的全部内容：只有方法、路径、状态码与耗时。
/// 请求头、请求体与查询串一概不记，因为凭据与口令可能就在其中；测试守着这一点。
public struct RequestLogEntry: Sendable, Equatable {
    public let method: String
    /// path 不含查询串。
    public let path: String
    /// status 是 HTTP 状态码；没收到响应（网络故障、超时、取消）时为 nil。
    public let status: Int?
    public let milliseconds: Int

    public init(method: String, path: String, status: Int?, milliseconds: Int) {
        self.method = method
        self.path = path
        self.status = status
        self.milliseconds = milliseconds
    }
}

/// RequestLog 收 `APIClient` 的请求记录；做成协议是为了测试里能换成收集器，断言里面没有凭据。
public protocol RequestLog: Sendable {
    func record(_ entry: RequestLogEntry)
}

/// OSRequestLog 把请求记录写进系统日志（`os.Logger`）。
public struct OSRequestLog: RequestLog {
    private let logger: Logger

    public init(subsystem: String = Bundle.main.bundleIdentifier ?? "dev.onebox.app") {
        logger = Logger(subsystem: subsystem, category: "api")
    }

    public func record(_ entry: RequestLogEntry) {
        let status = entry.status.map(String.init) ?? "无响应"
        logger.info(
            "\(entry.method, privacy: .public) \(entry.path, privacy: .public) \(status, privacy: .public) \(entry.milliseconds) ms"
        )
    }
}

/// NoRequestLog 什么也不记。
public struct NoRequestLog: RequestLog {
    public init() {}
    public func record(_ entry: RequestLogEntry) {}
}
