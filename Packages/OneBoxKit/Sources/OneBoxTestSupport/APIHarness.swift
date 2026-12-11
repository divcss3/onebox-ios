import Foundation
import OneBoxCore

/// APIHarness 把一个 `APIClient` 与它的全部替身装在一起，各测试目标共用。
public struct APIHarness: Sendable {
    public let transport = StubTransport()
    public let credentials: StubCredentials
    public let clock = ManualClock()
    public let log = RecordingRequestLog()
    public let unauthorized = CallCounter()
    public let api: APIClient

    public init(gateToken: String? = nil, sessionToken: String? = nil, baseURL: String = "https://box.example.test") {
        let credentials = StubCredentials(gateToken: gateToken, sessionToken: sessionToken)
        let transport = transport
        let clock = clock
        let log = log
        let unauthorized = unauthorized
        self.credentials = credentials
        api = APIClient(
            baseURL: URL(string: baseURL)!,
            transport: transport,
            credentials: credentials,
            clock: clock,
            log: log,
            onUnauthorized: { unauthorized.increment() })
    }
}
