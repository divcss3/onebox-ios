#if DEBUG
    import Foundation
    import OneBoxCore
    import OneBoxShell
    import UIKit

    /// FixtureLaunch 是夹具模式的装配：App 带着 `-OneBoxFixtureMode YES` 启动时，用夹具文件代替真实网络、
    /// 用内存代替钥匙串与 `UserDefaults`，让整个 App 在没有服务器的模拟器里原样跑起来。只在 Debug 构建里存在。
    ///
    /// 启动参数（都走 `UserDefaults` 的参数域）：
    /// - `-OneBoxFixtureMode YES` 打开夹具模式；
    /// - `-OneBoxFixtureScenario <名>` 选夹具的场景覆盖（见 `Fixtures/routes.json`）；
    /// - `-OneBoxSignedIn YES` 跳过敲门与登录，凭据直接是写好的假值；
    /// - `-OneBoxOpenTool <id>` 直接进某个应用（`DebugRoute` 读它）。
    ///
    /// 夹具模式绝不读写真实的钥匙串：这里用的口令与令牌全是明显的假值，服务器是保留域名 `.test`，永远连不到真实的机器。
    @MainActor
    struct FixtureLaunch {
        let auth: AuthStore
        let tools: [ToolDescriptor]
        let openToolID: String?

        /// server 是夹具模式连着的「服务器」，保留的 `.test` 域名（RFC 6761）。
        static let server = ServerAddress("https://box.example.test")!
        /// secret 是 24 位的假口令。
        static let secret = GateSecret("FixtureSecret_0000000001")!
        /// gateToken 到期时间是 2100 年，所以夹具模式里永远不会触发静默敲门。
        static let gateToken = GateToken("4102444800." + String(repeating: "0", count: 64))!
        static let sessionToken = "FixtureSession_0000000001"

        /// make 在没有 `-OneBoxFixtureMode YES` 时返回 nil；夹具装配失败（路由表坏了）直接终止：
        /// 这是开发用的工具，静悄悄地退回真实网络比崩溃更危险。
        static func make(defaults: UserDefaults = .standard) -> FixtureLaunch? {
            guard defaults.bool(forKey: "OneBoxFixtureMode") else { return nil }
            // 夹具模式只给界面测试与截图用：系统菜单的动画在模拟器上不会发出「动画完成」通知，
            // XCUITest 每次点开菜单都要空等 60 秒；这里直接关掉 UIKit 动画，截图也就停在最终状态。
            UIView.setAnimationsEnabled(false)
            guard let root = Bundle.main.url(forResource: "Fixtures", withExtension: nil) else {
                preconditionFailure("App 包里没有 Fixtures 目录")
            }
            let router: FixtureRouter
            do {
                router = try FixtureRouter(root: root, scenario: defaults.string(forKey: "OneBoxFixtureScenario"))
            } catch {
                preconditionFailure("夹具路由表装配失败：\(error)")
            }
            let signedIn = defaults.bool(forKey: "OneBoxSignedIn")
            let vault = CredentialVault(
                secrets: InMemorySecretStore(), servers: InMemoryServerAddressStore(signedIn ? server : nil))
            if signedIn {
                do {
                    try vault.save(secret: secret)
                    try vault.save(gateToken: gateToken)
                    try vault.save(sessionToken: sessionToken)
                } catch {
                    preconditionFailure("夹具凭据写入失败：\(error)")
                }
            }
            let auth = AuthStore(vault: vault, transport: FixtureTransport(router: router))
            let openTool = defaults.string(forKey: "OneBoxOpenTool")
            // 探针不进注册表：只有明确要求打开它的时候才加进应用清单。
            let registered =
                openTool == ProbeTool.id ? ToolRegistry.descriptors + [ProbeTool.descriptor] : ToolRegistry.descriptors
            let scenario = defaults.string(forKey: "OneBoxFixtureScenario")
            let tools =
                registered
                .map(FixtureVideoSources.install(on:))
                .map { FixtureBluetooth.install(on: $0, scenario: scenario) }
                .map { FixturePlaces.install(on: $0, scenario: scenario) }
                .map { FixtureV2exImages.install(on: $0) }
            return FixtureLaunch(auth: auth, tools: tools, openToolID: openTool)
        }
    }
#endif
