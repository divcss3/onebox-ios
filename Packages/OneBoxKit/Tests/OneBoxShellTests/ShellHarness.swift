import Foundation
import OneBoxCore
import OneBoxTestSupport

/// 假门禁令牌：形状与真的一样（10 位过期秒数加 64 位十六进制），值一眼看得出是假的。
let fakeGateToken = "4102444800." + String(repeating: "0", count: 64)

/// ShellHarness 把一个 `APIClient` 与它的替身装在一起：桩传输、桩凭据、手动时钟、未授权计数。每个测试自己造一个。
/// 请求自己的时钟（总时限、事件流的静默计时）与被测模型的时钟（重连退避、轮询间隔）是两个，互不推动，
/// 测试才能分别精确地走时间。
struct ShellHarness: Sendable {
    let transport = StubTransport()
    let credentials = StubCredentials(gateToken: fakeGateToken)
    let clock = ManualClock()
    let apiClock = ManualClock()
    let unauthorized = CallCounter()
    let api: APIClient

    init(transport: (any HTTPTransport)? = nil) {
        let unauthorized = unauthorized
        api = APIClient(
            baseURL: URL(string: "https://box.example.test")!, transport: transport ?? self.transport,
            credentials: credentials, clock: apiClock, log: NoRequestLog(), onUnauthorized: { unauthorized.increment() }
        )
    }
}
