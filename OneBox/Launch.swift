import Foundation
import OneBoxCore
import OneBoxShell

/// Launch 是启动时装配好的东西：认证状态机、应用清单，以及（只有调试与界面测试用）要直接进入的应用。
///
/// 这里是 App 里唯一造钥匙串与真实网络传输的地方。夹具模式（只在 Debug 构建里有）在它之前就返回，
/// 所以夹具模式永远碰不到真实的钥匙串与服务器地址；`scripts/ios-architecture.test.mjs` 守着 `KeychainSecretStore` 只在这一个文件里出现。
struct Launch {
    let auth: AuthStore
    let tools: [ToolDescriptor]
    let openToolID: String?

    /// make 的 `defaults` 是读夹具开关的地方（只在 Debug 里有用）；宿主测试传一个临时套件，才不会碰 App 真正的 `UserDefaults`。
    @MainActor
    static func make(defaults: UserDefaults = .standard) -> Launch {
        #if DEBUG
            if let fixture = FixtureLaunch.make(defaults: defaults) {
                return Launch(auth: fixture.auth, tools: fixture.tools, openToolID: fixture.openToolID)
            }
        #endif
        let vault = CredentialVault(secrets: KeychainSecretStore(), servers: UserDefaultsServerAddressStore())
        // 设备的蓝牙口令也只放钥匙串，但单独一个服务名：退出登录时清的是登录凭据，用户不必为此重新输一遍设备口令。
        let bluetoothPasscodes = KeychainSecretStore(
            service: "\(Bundle.main.bundleIdentifier ?? "OneBox").bluetooth")
        return Launch(
            auth: AuthStore(vault: vault, transport: URLSessionTransport()),
            tools: ToolRegistry.descriptors.map {
                WeizhangDeviceInstaller.install(on: $0, passcodes: bluetoothPasscodes)
            },
            openToolID: nil)
    }
}
