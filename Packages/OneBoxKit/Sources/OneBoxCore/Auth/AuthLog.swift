import Foundation
import OSLog

/// PhaseName 是认证状态的名字，日志里只写名字，不写状态带的内容（身份、错误文字）。
public enum PhaseName: String, Sendable, Equatable {
    case launching = "启动中"
    case needsKnock = "需要敲门"
    case needsLogin = "需要登录"
    case ready = "已登录"
    case unreachable = "连不上"
}

/// VaultItem 是钥匙串里写失败的那一项的名字。
public enum VaultItem: String, Sendable, Equatable {
    case gateSecret = "口令"
    case gateToken = "门禁令牌"
    case sessionToken = "会话令牌"
}

/// AuthEvent 是认证流程里值得记下的事。
///
/// 日志是最容易把凭据泄露出去的地方，所以这里不靠「记得别写」：每个事件只带固定的名字与布尔值、个数，
/// 类型上就没有放口令、令牌、验证码或邮箱的位置。要新增事件，也只加这样的字段。
public enum AuthEvent: Sendable, Equatable, CustomStringConvertible {
    case started(server: Bool, secret: Bool, gateToken: Bool, session: Bool)
    case vaultReadFailed(count: Int)
    case vaultWriteFailed(VaultItem)
    case knockStarted(silent: Bool)
    case knockSucceeded
    case knockRejected
    case knockRateLimited
    case knockUnreachable
    case knockThrottled
    case gateTokenRenewed
    case identityResolved(signedIn: Bool)
    case recheckStarted
    case recheckInconclusive
    case codeRequested
    case signedIn
    case signedOut
    case serverForgotten
    case phaseChanged(PhaseName)

    public var description: String {
        switch self {
        case .started(let server, let secret, let gateToken, let session):
            "启动：服务器 \(flag(server))，口令 \(flag(secret))，门禁令牌 \(flag(gateToken))，会话 \(flag(session))"
        case .vaultReadFailed(let count): "钥匙串有 \(count) 项读不出来"
        case .vaultWriteFailed(let item): "钥匙串写入失败：\(item.rawValue)"
        case .knockStarted(let silent): silent ? "开始静默敲门" : "开始敲门"
        case .knockSucceeded: "敲门成功"
        case .knockRejected: "敲门被拒绝（404）"
        case .knockRateLimited: "敲门被限流"
        case .knockUnreachable: "敲门没连上"
        case .knockThrottled: "静默敲门被节流，没有发出"
        case .gateTokenRenewed: "门禁令牌已被服务器续期"
        case .identityResolved(let signedIn): signedIn ? "身份确认：已登录" : "身份确认：未登录"
        case .recheckStarted: "收到未授权，重新判定"
        case .recheckInconclusive: "重新判定没有结论，保持原状"
        case .codeRequested: "已要验证码"
        case .signedIn: "登录成功"
        case .signedOut: "已退出登录"
        case .serverForgotten: "已忘记服务器"
        case .phaseChanged(let name): "状态变为：\(name.rawValue)"
        }
    }

    private func flag(_ value: Bool) -> String { value ? "有" : "无" }
}

/// AuthLog 收认证流程的事件；做成协议是为了测试里能换成收集器，断言里面没有凭据。
public protocol AuthLog: Sendable {
    func record(_ event: AuthEvent)
}

/// OSAuthLog 把认证事件写进系统日志（`os.Logger`）。
public struct OSAuthLog: AuthLog {
    private let logger: Logger

    public init(subsystem: String = Bundle.main.bundleIdentifier ?? "dev.onebox.app") {
        logger = Logger(subsystem: subsystem, category: "auth")
    }

    public func record(_ event: AuthEvent) {
        logger.info("\(event.description, privacy: .public)")
    }
}

/// NoAuthLog 什么也不记。
public struct NoAuthLog: AuthLog {
    public init() {}

    public func record(_ event: AuthEvent) {}
}
