import OneBoxCore
import Synchronization

/// StubCredentials 是测试用的凭据来源：令牌由测试直接给，并记下服务器续期时存进来的新门禁令牌。
public final class StubCredentials: CredentialSource {
    private struct State {
        var gate: String?
        var session: String?
        var renewed: [String] = []
    }

    private let state: Mutex<State>

    public init(gateToken: String? = nil, sessionToken: String? = nil) {
        state = Mutex(State(gate: gateToken, session: sessionToken))
    }

    public func gateToken() async -> String? { state.withLock { $0.gate } }

    public func sessionToken() async -> String? { state.withLock { $0.session } }

    public func store(renewedGateToken token: String) async {
        state.withLock {
            $0.gate = token
            $0.renewed.append(token)
        }
    }

    /// renewedGateTokens 是服务器续期时存进来的门禁令牌，按先后排列。
    public var renewedGateTokens: [String] { state.withLock { $0.renewed } }

    /// setSessionToken 模拟登录或退出。
    public func setSessionToken(_ token: String?) { state.withLock { $0.session = token } }
}

/// RecordingRequestLog 收集 `APIClient` 写出的请求记录，用来断言日志里有什么、没有什么。
public final class RecordingRequestLog: RequestLog {
    private let storage = Mutex<[RequestLogEntry]>([])

    public init() {}

    public func record(_ entry: RequestLogEntry) { storage.withLock { $0.append(entry) } }

    /// entries 是已记录的全部条目，按先后排列。
    public var entries: [RequestLogEntry] { storage.withLock { $0 } }
}
