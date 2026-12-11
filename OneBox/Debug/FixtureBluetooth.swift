#if DEBUG
    import Foundation
    import OneBoxCore
    import OneBoxShell
    import SwiftUI
    import ToolWeizhang

    /// FixtureBluetoothTransport 是夹具模式里的假蓝牙：把 `FakeMarksFirmware`（按固件真实行为写的假设备）接到传输这一层，
    /// 所以违章举报页的「设备蓝牙」在模拟器里也能整条走通：找设备、连上、对时、读记录、上报并清除、删除、清空。
    /// 模拟器没有蓝牙，真实的 `CoreBluetoothTransport` 只能在真机上验证（见 `docs/ios.md`）。
    @MainActor
    final class FixtureBluetoothTransport: BluetoothTransport {
        /// Behavior 是夹具场景要造的几种情形（场景名见 `FixtureBluetooth.install`）。
        enum Behavior {
            case normal
            /// notFound：附近没有这台设备。
            case notFound
            /// lost：连上、读完记录之后，下一条命令发出去设备就断开了（重启或离得太远）。
            case lost
        }

        let events: AsyncStream<BluetoothEvent>

        private let sink: AsyncStream<BluetoothEvent>.Continuation
        private let firmware: FakeMarksFirmware
        private let behavior: Behavior
        /// loggedBefore 是这次连接开始时设备已收过的命令数：设备在几次连接之间是同一台，`lost` 只数这次连接里发的。
        private let loggedBefore: Int
        private var connected = false

        init(firmware: FakeMarksFirmware, behavior: Behavior) {
            let made = AsyncStream<BluetoothEvent>.makeStream()
            events = made.stream
            sink = made.continuation
            self.firmware = firmware
            self.behavior = behavior
            loggedBefore = firmware.commandLog.count
        }

        func pick(timeout: Duration) async throws -> String {
            try await Task.sleep(for: .milliseconds(200))
            if behavior == .notFound { throw BleError(.connectFailed) }
            return "Weizhang-C5"
        }

        func establish(timeout: Duration) async throws {
            try await Task.sleep(for: .milliseconds(100))
            connected = true
        }

        func write(_ chunk: Data) async throws {
            guard connected else { throw BleError(.disconnected) }
            let notifications = firmware.receive(chunk)
            // 对时与读列表是连接时的两条命令；之后的第一条命令就让设备「掉线」，且不回应。
            if behavior == .lost, firmware.commandLog.count - loggedBefore > 2 {
                connected = false
                sink.yield(.disconnected)
                return
            }
            for notification in notifications { sink.yield(.data(notification)) }
        }

        func disconnect() async {
            connected = false
        }
    }

    /// FixtureBluetooth 给夹具模式里的违章举报页装上假蓝牙：设备上有三条记录（两条有时间、一条时间未知），蓝牙口令是明显的假值。
    /// 口令存在内存里，所以每次启动都要重新输入一次，也就把「填口令」这一步演示了。
    enum FixtureBluetooth {
        static let passcode = "fixture-ble-token"

        /// install 按场景选假设备的情形：`marks-device-not-found`（附近没有设备）、`marks-device-lost`（连上后掉线），
        /// 其余都是正常的设备；别的应用原样返回。
        @MainActor
        static func install(on descriptor: ToolDescriptor, scenario: String?) -> ToolDescriptor {
            guard descriptor.meta.id == "weizhang" else { return descriptor }
            let behavior: FixtureBluetoothTransport.Behavior =
                switch scenario {
                case "marks-device-not-found": .notFound
                case "marks-device-lost": .lost
                default: .normal
                }
            // 同一次运行里设备只有一台：上报、删除之后再连上，看到的是剩下的记录。
            let firmware = FakeMarksFirmware(
                passcode: passcode,
                records: [
                    .init(id: 101, epochMs: 1_796_695_200_000),
                    .init(id: 102, epochMs: 1_796_699_109_000),
                    .init(id: 103, epochMs: 0),
                ])
            let services = WeizhangDeviceServices(
                makeTransport: { FixtureBluetoothTransport(firmware: firmware, behavior: behavior) },
                passcodes: InMemorySecretStore())
            let makeRoot = descriptor.makeRoot
            return ToolDescriptor(
                meta: descriptor.meta,
                makeRoot: { AnyView(makeRoot().environment(\.weizhangDevice, services)) })
        }
    }
#endif
