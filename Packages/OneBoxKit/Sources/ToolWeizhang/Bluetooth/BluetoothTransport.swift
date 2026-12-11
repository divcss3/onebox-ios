import Foundation
import OneBoxCore
import SwiftUI

/// BluetoothEvent 是传输层往上报的两种事：设备通知来的一包字节，以及连上之后意外断开。
public enum BluetoothEvent: Sendable, Equatable {
    case data(Data)
    case disconnected
}

/// BluetoothTransport 是蓝牙最薄的一层：找设备、连上并订阅、写一包、断开、收设备的通知。
/// 它只管「怎么碰到硬件」，不认识命令，也不切包、不重试：这些在 `BleLink`，所以协议与上报流程都能在没有蓝牙的地方
/// （模拟器、单元测试）用一个假传输完整地走一遍；真实的实现是 `CoreBluetoothTransport`。
///
/// 一个传输对应一次连接：断开之后要用新的，`WeizhangDeviceServices.makeTransport` 每次连接造一个。
@MainActor
public protocol BluetoothTransport: AnyObject {
    /// events 是设备的通知与意外断开。它在 `pick` 之前就要能订阅，连接过程中到的通知也不能丢（缓存到有人读为止）。
    var events: AsyncStream<BluetoothEvent> { get }

    /// pick 找名字以 `Weizhang` 开头的设备并选定它，返回设备的名字；`timeout` 内找不到抛 `BleError(.connectFailed)`，
    /// 蓝牙关着或没授权抛 `.adapterUnavailable`，这台机器没有蓝牙抛 `.unsupported`。被取消时抛 `CancellationError`。
    func pick(timeout: Duration) async throws -> String

    /// establish 连上选定的设备、查出串口服务的两个特征值并订阅通知；设备上没有这个服务抛 `.notOurDevice`。
    func establish(timeout: Duration) async throws

    /// write 写一包（不超过 20 字节）。
    func write(_ chunk: Data) async throws

    /// disconnect 主动断开：可以重复调用，也不会产生 `.disconnected` 事件（那是给意外断开的）。
    func disconnect() async
}

/// WeizhangDeviceServices 是外壳交给违章举报页的、碰设备用的两样东西：造蓝牙传输的办法与存蓝牙口令的地方。
/// 真机上是 `CoreBluetoothTransport` 与钥匙串；夹具模式与测试里换成假固件与内存（见 `OneBox/Debug/FixtureBluetooth.swift`）。
public struct WeizhangDeviceServices: Sendable {
    public let makeTransport: @MainActor @Sendable () -> any BluetoothTransport
    public let passcodes: any SecretStore

    public init(makeTransport: @escaping @MainActor @Sendable () -> any BluetoothTransport, passcodes: any SecretStore)
    {
        self.makeTransport = makeTransport
        self.passcodes = passcodes
    }
}

extension EnvironmentValues {
    /// weizhangDevice 是外壳装进来的设备能力；没装（预览、没有蓝牙的环境）时「打点记录」里不出现「设备蓝牙」这一块。
    @Entry public var weizhangDevice: WeizhangDeviceServices?
}
