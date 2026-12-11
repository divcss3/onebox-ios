import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxDesign

/// DesignHarness 给设计层的测试造一个 `ToolContext`：真的 `APIClient`，网络与凭据都是桩。
@MainActor
struct DesignHarness {
    let transport = StubTransport()
    let toasts = ToastCenter(clock: ManualClock())
    let context: ToolContext
    let api: APIClient

    init() {
        let api = APIClient(
            baseURL: URL(string: "https://box.example.test")!,
            transport: transport,
            credentials: StubCredentials(
                gateToken: "4102444800." + String(repeating: "0", count: 64), sessionToken: "t"))
        self.api = api
        context = ToolContext(
            api: api,
            identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
            server: ServerInfo(address: ServerAddress("https://box.example.test")!),
            tools: [],
            toasts: toasts)
    }
}

struct ServerInfoTests {
    @Test("公开链接 = 服务器地址 + 路径，带端口与 http 的内网地址也对")
    func publicURLJoinsAddressAndPath() {
        let https = ServerInfo(address: ServerAddress("https://box.example.test")!)
        #expect(https.publicURL(path: "/file/Ab1234")?.absoluteString == "https://box.example.test/file/Ab1234")
        let lan = ServerInfo(address: ServerAddress("http://192.0.2.7:18080")!)
        #expect(lan.publicURL(path: "/file/Ab1234")?.absoluteString == "http://192.0.2.7:18080/file/Ab1234")
    }

    @Test("服务器版本取不到时是 nil，取到了可以补上")
    func versionIsOptional() {
        var info = ServerInfo(address: ServerAddress("https://box.example.test")!)
        #expect(info.version == nil)
        info.version = "V26.12.1"
        #expect(info.version == "V26.12.1")
    }
}

@MainActor
struct ToolContextTests {
    let harness = DesignHarness()

    @Test("成功：交回结果，不弹提示")
    func performReturnsValue() async {
        let value = await harness.context.perform { 42 }
        #expect(value == 42)
        #expect(harness.toasts.toasts.isEmpty)
    }

    @Test("写失败弹错误提示，用服务器的原话，并交回 nil")
    func performToastsServerMessage() async {
        let value: Int? = await harness.context.perform { () throws -> Int in
            throw ApiError(status: 400, message: "名字已经存在")
        }
        #expect(value == nil)
        #expect(harness.toasts.toasts.map(\.kind) == [.error])
        #expect(harness.toasts.toasts.map(\.message) == ["名字已经存在"])
    }

    @Test("没连上服务器的失败也弹，文案是网络层固定的那句")
    func performToastsNetworkFailure() async {
        let _: Int? = await harness.context.perform { () throws -> Int in
            throw ApiError(status: 0, message: Messages.networkFailure)
        }
        #expect(harness.toasts.toasts.map(\.message) == [Messages.networkFailure])
    }

    @Test("不是 ApiError 的错误用兜底文案：堆栈式的话对用户没用")
    func performUsesFallbackForUnknownErrors() async {
        struct Internal: Error {}
        let _: Int? = await harness.context.perform { () throws -> Int in throw Internal() }
        #expect(harness.toasts.toasts.map(\.message) == [Messages.fallbackFailure])
    }

    @Test("取消不是失败，不弹提示")
    func performIgnoresCancellation() async {
        let value: Int? = await harness.context.perform { () throws -> Int in throw CancellationError() }
        #expect(value == nil)
        #expect(harness.toasts.toasts.isEmpty)
    }

    @Test("被门禁挡下（请先登录）不弹：认证流程会接手，再弹一条只会添乱")
    func performIgnoresGateRefusal() async {
        let value: Int? = await harness.context.perform { () throws -> Int in
            throw ApiError(status: 401, message: Messages.gateRefused)
        }
        #expect(value == nil)
        #expect(harness.toasts.toasts.isEmpty)
    }

    @Test("别的 401 照常弹：只有「请先登录」才免弹")
    func performToastsOtherUnauthorized() async {
        let _: Int? = await harness.context.perform { () throws -> Int in
            throw ApiError(status: 401, message: Messages.wrongCode)
        }
        #expect(harness.toasts.toasts.map(\.message) == [Messages.wrongCode])
    }

    @Test("同一句失败连着来只留一条提示：网络不稳时几个请求会一起失败")
    func performDedupesRepeatedFailures() async {
        for _ in 0..<3 {
            let _: Int? = await harness.context.perform { () throws -> Int in
                throw ApiError(status: 0, message: Messages.networkFailure)
            }
        }
        #expect(harness.toasts.toasts.count == 1)
    }
}
