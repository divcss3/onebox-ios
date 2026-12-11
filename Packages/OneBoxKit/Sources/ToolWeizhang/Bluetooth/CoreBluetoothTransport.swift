@preconcurrency import CoreBluetooth
import Foundation

/// CoreBluetoothTransport 是 `BluetoothTransport` 在真机上的实现：用系统的 CoreBluetooth 找名字以 `Weizhang` 开头的设备、
/// 连上它的串口服务（Nordic UART 风格，UUID 与固件 `main.cpp` 的 `SERVICE_UUID`、`RX_UUID`、`TX_UUID` 一致）、订阅通知。
///
/// 模拟器上没有蓝牙，这份代码没有在真机上验证过（见 `docs/ios.md`）；协议与上报流程都在它之上、由假传输测过，
/// 它自己只做「碰到硬件」这一薄层。蓝牙权限的弹窗在第一次 `pick` 时才出现，不是 App 一启动就问。
@MainActor
public final class CoreBluetoothTransport: NSObject, BluetoothTransport {
    /// 与固件 `main.cpp` 的 `SERVICE_UUID`、`RX_UUID`、`TX_UUID` 一致：RX 是手机写、TX 是设备通知。
    static let serviceUUID = CBUUID(string: "6e400001-b5a3-f393-e0a9-e50e24dcca9e")
    static let rxUUID = CBUUID(string: "6e400002-b5a3-f393-e0a9-e50e24dcca9e")
    static let txUUID = CBUUID(string: "6e400003-b5a3-f393-e0a9-e50e24dcca9e")
    static let namePrefix = "Weizhang"
    /// stateTimeout 是等蓝牙状态明确下来最多多久：第一次用时系统要弹授权框，用户看懂并点完需要些时间。
    static let stateTimeout: Duration = .seconds(30)
    /// collectWindow 是找到第一台之后再等多久：附近可能有几台，取信号最强的（最近的）那一台。
    static let collectWindow: Duration = .seconds(1)
    /// writeTimeout 是写一包最多等多久。
    static let writeTimeout: Duration = .seconds(5)

    public nonisolated let events: AsyncStream<BluetoothEvent>

    private let eventSink: AsyncStream<BluetoothEvent>.Continuation
    private var manager: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var service: CBService?
    private var rx: CBCharacteristic?
    private var tx: CBCharacteristic?
    private var found: [UUID: Candidate] = [:]
    /// closing 为真时的断开是我们自己要的，不报给上层；每次 `establish` 开始时清掉。
    private var closing = false

    private let stateWait = Waiter<CBManagerState>()
    private let firstFoundWait = Waiter<Void>()
    private let connectWait = Waiter<Void>()
    private let servicesWait = Waiter<Void>()
    private let characteristicsWait = Waiter<Void>()
    private let notifyWait = Waiter<Void>()
    private let writeWait = Waiter<Void>()
    private let readyWait = Waiter<Void>()

    private struct Candidate {
        let peripheral: CBPeripheral
        let name: String
        var rssi: Int
    }

    public override init() {
        let made = AsyncStream<BluetoothEvent>.makeStream()
        events = made.stream
        eventSink = made.continuation
        super.init()
    }

    // MARK: BluetoothTransport

    public func pick(timeout: Duration) async throws -> String {
        let central = try await poweredManager()
        found = [:]
        peripheral = nil
        defer { central.stopScan() }
        try await firstFoundWait.wait(timeout: timeout, timeoutError: BleError(.connectFailed)) {
            // 不按服务过滤：固件不一定把服务 UUID 放进广播，网页端也是只按名字认。重复的广播要收，信号强弱靠它更新。
            central.scanForPeripherals(
                withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        }
        // 第一台出现后再收集一会儿，取最近的。
        try await Task.sleep(for: Self.collectWindow)
        guard let best = found.values.max(by: { $0.rssi < $1.rssi }) else { throw BleError(.connectFailed) }
        peripheral = best.peripheral
        best.peripheral.delegate = self
        return best.name
    }

    public func establish(timeout: Duration) async throws {
        guard let central = manager, let target = peripheral else { throw BleError(.connectFailed) }
        closing = false
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        func remaining() -> Duration { max(clock.now.duration(to: deadline), .milliseconds(1)) }

        try await connectWait.wait(timeout: remaining(), timeoutError: BleError(.connectFailed)) {
            central.connect(target, options: nil)
        }
        try await servicesWait.wait(timeout: remaining(), timeoutError: BleError(.connectFailed)) {
            target.discoverServices([Self.serviceUUID])
        }
        guard let service else { throw BleError(.notOurDevice) }
        try await characteristicsWait.wait(timeout: remaining(), timeoutError: BleError(.connectFailed)) {
            target.discoverCharacteristics([Self.rxUUID, Self.txUUID], for: service)
        }
        guard let tx, rx != nil else { throw BleError(.notOurDevice) }
        // 先挂监听再订阅：订阅一成功设备就可能马上推东西（通知先进 `events` 的缓冲，等上层来取）。
        try await notifyWait.wait(timeout: remaining(), timeoutError: BleError(.connectFailed)) {
            target.setNotifyValue(true, for: tx)
        }
    }

    public func write(_ chunk: Data) async throws {
        guard let target = peripheral, let rx, target.state == .connected else { throw BleError(.disconnected) }
        if rx.properties.contains(.write) {
            // 带回应的最稳（有流控）。
            try await writeWait.wait(timeout: Self.writeTimeout, timeoutError: BleError(.writeFailed)) {
                target.writeValue(chunk, for: rx, type: .withResponse)
            }
        } else {
            if !target.canSendWriteWithoutResponse {
                try await readyWait.wait(timeout: Self.writeTimeout, timeoutError: BleError(.writeFailed)) {}
            }
            target.writeValue(chunk, for: rx, type: .withoutResponse)
        }
    }

    public func disconnect() async {
        closing = true
        manager?.stopScan()
        failAll(BleError(.disconnected))
        if let target = peripheral, target.state != .disconnected {
            manager?.cancelPeripheralConnection(target)
        }
        service = nil
        rx = nil
        tx = nil
    }

    // MARK: 内部

    /// poweredManager 造出系统的蓝牙管理器（授权弹窗此刻才出现），等它的状态明确下来：开着才往下走。
    private func poweredManager() async throws -> CBCentralManager {
        let central =
            manager
            ?? CBCentralManager(
                delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true])
        manager = central
        var state = central.state
        if state == .unknown || state == .resetting {
            state = try await stateWait.wait(timeout: Self.stateTimeout, timeoutError: BleError(.adapterUnavailable)) {}
        }
        switch state {
        case .poweredOn: return central
        case .unsupported: throw BleError(.unsupported)
        default: throw BleError(.adapterUnavailable)
        }
    }

    private func failAll(_ error: any Error) {
        stateWait.fail(error)
        firstFoundWait.fail(error)
        for waiter in [connectWait, servicesWait, characteristicsWait, notifyWait, writeWait, readyWait] {
            waiter.fail(error)
        }
    }

    private static func localName(_ peripheral: CBPeripheral, _ advertisement: [String: Any]) -> String? {
        // 广播里的名字才是设备现在的名字；`peripheral.name` 是系统缓存的，改过名字的设备会对不上。
        (advertisement[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
    }
}

// MARK: 系统的回调

/// 管理器与外设的代理都在主队列上回调（`CBCentralManager` 用 `queue: .main` 创建），所以用 `@preconcurrency` 的一致性，
/// 让这些方法直接在主 actor 上实现。
extension CoreBluetoothTransport: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .unknown, central.state != .resetting { stateWait.succeed(central.state) }
        // 连着的时候蓝牙被关掉，系统不一定再单独通知断开。
        if central.state != .poweredOn, peripheral?.state == .connected { handleDisconnect() }
    }

    public func centralManager(
        _ central: CBCentralManager, didDiscover discovered: CBPeripheral, advertisementData: [String: Any],
        rssi signal: NSNumber
    ) {
        guard let name = Self.localName(discovered, advertisementData), name.hasPrefix(Self.namePrefix) else { return }
        // 0x7f（127）是系统「读不到信号强度」的占位值，当成最弱。
        let strength = signal.intValue == 127 ? Int.min : signal.intValue
        found[discovered.identifier] = Candidate(peripheral: discovered, name: name, rssi: strength)
        firstFoundWait.succeed(())
    }

    public func centralManager(_ central: CBCentralManager, didConnect connected: CBPeripheral) {
        connectWait.succeed(())
    }

    public func centralManager(
        _ central: CBCentralManager, didFailToConnect failed: CBPeripheral, error: (any Error)?
    ) {
        connectWait.fail(BleError(.connectFailed))
    }

    public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral disconnected: CBPeripheral, error: (any Error)?
    ) {
        handleDisconnect()
    }

    private func handleDisconnect() {
        failAll(BleError(.disconnected))
        guard !closing else { return }
        eventSink.yield(.disconnected)
    }
}

extension CoreBluetoothTransport: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        if error != nil {
            servicesWait.fail(BleError(.connectFailed))
            return
        }
        service = peripheral.services?.first { $0.uuid == Self.serviceUUID }
        servicesWait.succeed(())
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?
    ) {
        if error != nil {
            characteristicsWait.fail(BleError(.connectFailed))
            return
        }
        rx = service.characteristics?.first { $0.uuid == Self.rxUUID }
        tx = service.characteristics?.first { $0.uuid == Self.txUUID }
        characteristicsWait.succeed(())
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        if error != nil || !characteristic.isNotifying {
            notifyWait.fail(BleError(.connectFailed))
        } else {
            notifyWait.succeed(())
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        guard error == nil, characteristic.uuid == Self.txUUID, let value = characteristic.value else { return }
        eventSink.yield(.data(value))
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        if error != nil {
            writeWait.fail(BleError(.writeFailed))
        } else {
            writeWait.succeed(())
        }
    }

    public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        readyWait.succeed(())
    }
}

// MARK: 等回调

/// Waiter 把「发起一个动作，等代理回调，超时或被取消就放弃」包成一次 `await`：同一时刻只有一个在等。
@MainActor
private final class Waiter<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, any Error>?
    private var deadline: Task<Void, Never>?

    /// wait 先登记等待，再执行 `start`（发起动作），所以回调不会比登记早到。取消时以 `CancellationError` 结束。
    func wait(timeout: Duration, timeoutError: BleError, start: () -> Void) async throws -> Value {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Value, any Error>) in
                self.continuation = continuation
                deadline = Task { [weak self] in
                    try? await Task.sleep(for: timeout)
                    guard !Task.isCancelled else { return }
                    self?.fail(timeoutError)
                }
                start()
            }
        } onCancel: {
            Task { @MainActor in self.fail(CancellationError()) }
        }
    }

    func succeed(_ value: Value) {
        finish { $0.resume(returning: value) }
    }

    func fail(_ error: any Error) {
        finish { $0.resume(throwing: error) }
    }

    private func finish(_ resume: (CheckedContinuation<Value, any Error>) -> Void) {
        deadline?.cancel()
        deadline = nil
        guard let pending = continuation else { return }
        continuation = nil
        resume(pending)
    }
}
