import Foundation

/// BleLinkOptions 是连接与写入的几个时间参数，默认值与 Web 的 `ble/link.ts` 一致；测试里换成零等待。
public struct BleLinkOptions: Sendable {
    /// scanTimeout 是找设备最多等多久：设备在身边时一两秒就找到，找不到多半是没开机、被别的手机连着或离得太远。
    public var scanTimeout: Duration
    /// connectTimeout 是每一次连接并订阅最多等多久。
    public var connectTimeout: Duration
    /// attempts 是连接最多试几次：设备偶尔头一次连不上，隔一会儿再试通常就好了。
    public var attempts: Int
    public var retryDelay: Duration
    /// chunkDelay 是写两包之间的间隔：固件一条一条读，写得太快会丢。
    public var chunkDelay: Duration

    public init(
        scanTimeout: Duration = .seconds(10), connectTimeout: Duration = .seconds(10), attempts: Int = 3,
        retryDelay: Duration = .milliseconds(1500), chunkDelay: Duration = .milliseconds(30)
    ) {
        self.scanTimeout = scanTimeout
        self.connectTimeout = connectTimeout
        self.attempts = attempts
        self.retryDelay = retryDelay
        self.chunkDelay = chunkDelay
    }
}

/// BleLink 在传输之上做三件事：连接（找设备加重试）、按 20 字节一包把一整行写出去、把到达的字节拼成整行交给上层。
/// 对应 Web 的 `ble/link.ts`；它不认识任何命令（命令在 `DeviceClient`），所以与设备的协议版本无关。
@MainActor
public final class BleLink {
    /// chunkSize 是每包最多的字节数：默认的 ATT 载荷是 20，设备不一定协商得更大。
    static let chunkSize = 20

    /// onLine 在设备发来一整行时被调用。
    public var onLine: ((String) -> Void)?
    /// onClose 只在连上之后意外断开时被调用一次；主动 `close()` 不会触发。
    public var onClose: (() -> Void)?

    private let transport: any BluetoothTransport
    private let options: BleLinkOptions
    private let clock: any Clock<Duration>
    private var reader = BleLineReader()
    private var pump: Task<Void, Never>?
    private var linked = false

    public init(
        transport: any BluetoothTransport, options: BleLinkOptions = BleLinkOptions(),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.transport = transport
        self.options = options
        self.clock = clock
    }

    public var isConnected: Bool { linked }

    /// connect 找设备并连上，返回设备的名字；整个过程失败（或被取消）就把一切收拾干净再抛出 `BleError`。
    /// 取消（用户点了取消，或页面关了）抛 `.cancelled`，调用方不必当成故障。
    public func connect() async throws -> String {
        guard pump == nil, !linked else {
            throw BleError(.connectFailed, message: WeizhangMessages.bleAlreadyConnected)
        }
        startPump()
        let name: String
        do {
            name = try await transport.pick(timeout: options.scanTimeout)
        } catch {
            await abandon()
            throw Self.normalize(error)
        }
        var failure = BleError(.connectFailed)
        for attempt in 1...max(options.attempts, 1) {
            do {
                try await transport.establish(timeout: options.connectTimeout)
                linked = true
                return name
            } catch {
                failure = Self.normalize(error)
                // 超时的连接请求有时过后才真正连上，留着会占住设备（它同一时刻只接一个连接），所以每次失败都先断开。
                await transport.disconnect()
                if failure.code == .cancelled || failure.code == .notOurDevice || attempt == options.attempts { break }
                do { try await clock.sleep(for: options.retryDelay) } catch {
                    failure = BleError(.cancelled)
                    break
                }
            }
        }
        await abandon()
        throw failure
    }

    /// send 把一整行文本按 20 字节一包写出去，两包之间隔一会儿。
    public func send(_ text: String) async throws {
        guard linked else { throw BleError(.disconnected) }
        let bytes = Data(text.utf8)
        var offset = 0
        while offset < bytes.count {
            let end = min(offset + Self.chunkSize, bytes.count)
            do {
                try await transport.write(Data(bytes[offset..<end]))
            } catch {
                throw BleError(.writeFailed)
            }
            offset = end
            // 最后一包之后不必再等；这里不能写成逗号分隔的两个条件：编译器会把 `<` … `>` 之间当成泛型参数。
            let more = offset < bytes.count
            if more && options.chunkDelay > .zero { try? await clock.sleep(for: options.chunkDelay) }
        }
    }

    /// close 主动断开：先把「已连上」清掉，传输随后报的断开就不会被当成意外。
    public func close() async {
        await abandon()
    }

    private func startPump() {
        let stream = transport.events
        pump = Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                self.handle(event)
            }
        }
    }

    private func handle(_ event: BluetoothEvent) {
        switch event {
        case .data(let data):
            for line in reader.push(data) { onLine?(line) }
        case .disconnected:
            // 还没连上时的断开归 `connect()` 的重试管，这里只处理连上之后的意外断开。
            guard linked else { return }
            linked = false
            stopPump()
            onClose?()
        }
    }

    private func abandon() async {
        linked = false
        stopPump()
        await transport.disconnect()
    }

    private func stopPump() {
        pump?.cancel()
        pump = nil
        reader.reset()
    }

    private static func normalize(_ error: any Error) -> BleError {
        if let error = error as? BleError { return error }
        if error is CancellationError { return BleError(.cancelled) }
        return BleError(.connectFailed)
    }
}
