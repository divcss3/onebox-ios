import OneBoxCore
import OneBoxShell
import SwiftUI
import ToolWeizhang

/// WeizhangDeviceInstaller 给违章举报的根视图装上「设备蓝牙」的能力：真实的 CoreBluetooth 传输，
/// 以及存蓝牙口令的地方（钥匙串，由 `Launch` 传进来；这里不造钥匙串）。
/// 工具包自己不认识外壳，也不碰钥匙串，能力都经环境值递进去；夹具模式换成假固件，见 `Debug/FixtureBluetooth.swift`。
enum WeizhangDeviceInstaller {
    /// install 只改违章举报，别的应用原样返回。
    @MainActor
    static func install(on descriptor: ToolDescriptor, passcodes: any SecretStore) -> ToolDescriptor {
        guard descriptor.meta.id == "weizhang" else { return descriptor }
        let services = WeizhangDeviceServices(makeTransport: { CoreBluetoothTransport() }, passcodes: passcodes)
        let makeRoot = descriptor.makeRoot
        return ToolDescriptor(
            meta: descriptor.meta,
            makeRoot: { AnyView(makeRoot().environment(\.weizhangDevice, services)) })
    }
}
