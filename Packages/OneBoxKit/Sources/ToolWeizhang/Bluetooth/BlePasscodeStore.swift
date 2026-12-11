import Foundation
import OneBoxCore

/// BlePasscodeStore 存设备的蓝牙口令（固件 `secrets.h` 里的 `WZ_BLE_AUTH_TOKEN`）：输入一次，记在这台手机的钥匙串里，不上服务器。
/// 它只防着「附近的人」经蓝牙翻动设备，不是上报口令（那个只在固件、云服务和 OneBox 里，从不到手机）。
/// 存哪里由外壳决定（`WeizhangDeviceServices.passcodes`）：真机上是钥匙串，夹具与测试里是内存。
public struct BlePasscodeStore: Sendable {
    static let key = "weizhang.ble.passcode"

    private let secrets: any SecretStore

    public init(secrets: any SecretStore) {
        self.secrets = secrets
    }

    /// read 读出已记下的口令；没有或读不出来都是空串（读不出来时用户只需要重新输一次）。
    public func read() -> String {
        ((try? secrets.read(Self.key)) ?? nil) ?? ""
    }

    /// write 记下口令（两端的空白去掉）；空串等于忘掉。存不下抛 `SecretStoreError`，调用方要告诉用户。
    public func write(_ passcode: String) throws {
        let trimmed = passcode.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try secrets.remove(Self.key)
        } else {
            try secrets.write(trimmed, for: Self.key)
        }
    }

    public func clear() throws {
        try secrets.remove(Self.key)
    }
}
