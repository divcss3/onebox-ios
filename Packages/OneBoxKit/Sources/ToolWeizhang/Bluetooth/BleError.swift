import Foundation
import OneBoxCore

/// BleErrorCode 是蓝牙这一段里能向用户讲清楚的失败：代码给程序判断，文字直接显示给人。
/// 对应 Web 的 `ble/errors.ts`；设备回的四种命令错误（`AUTH_FAILED`、`BAD_CMD`、`NOT_FOUND`、`SAVE_FAILED`）与它同名。
public enum BleErrorCode: String, Sendable, CaseIterable {
    case unsupported
    case cancelled
    case adapterUnavailable
    case connectFailed
    case notOurDevice
    case writeFailed
    case disconnected
    case timeout
    case authFailed
    case badCommand
    case notFound
    case saveFailed
    case noDeviceID
    case uploadedNotDeleted

    /// text 是这种失败的默认说法。
    var text: String {
        switch self {
        case .unsupported: WeizhangMessages.bleUnsupported
        case .cancelled: WeizhangMessages.bleCancelled
        case .adapterUnavailable: WeizhangMessages.bleAdapterUnavailable
        case .connectFailed: WeizhangMessages.bleConnectFailed
        case .notOurDevice: WeizhangMessages.bleNotOurDevice
        case .writeFailed: WeizhangMessages.bleWriteFailed
        case .disconnected: WeizhangMessages.bleDisconnected
        case .timeout: WeizhangMessages.bleTimeout
        case .authFailed: WeizhangMessages.bleAuthFailed
        case .badCommand: WeizhangMessages.bleBadCommand
        case .notFound: WeizhangMessages.bleNotFound
        case .saveFailed: WeizhangMessages.bleSaveFailed
        case .noDeviceID: WeizhangMessages.bleNoDeviceID
        case .uploadedNotDeleted: WeizhangMessages.bleUploadedNotDeleted
        }
    }

    /// deviceCode 把设备回的错误代码（固件里的写法）翻成这里的代码；设备自己按键时主动报的（比如存储已满的 `FULL`）不是命令的回应，返回 nil。
    static func deviceCode(_ code: String) -> BleErrorCode? {
        switch code {
        case "AUTH_FAILED": .authFailed
        case "BAD_CMD": .badCommand
        case "NOT_FOUND": .notFound
        case "SAVE_FAILED": .saveFailed
        default: nil
        }
    }
}

/// BleError 是蓝牙这一段的失败。
public struct BleError: Error, Equatable, Sendable {
    public let code: BleErrorCode
    /// message 是直接显示给人的话；没另外写就是这种失败的默认说法。
    public let message: String

    public init(_ code: BleErrorCode, message: String? = nil) {
        self.code = code
        self.message = message ?? code.text
    }
}

/// describeBleError 把任何失败变成一句给人看的话：蓝牙自己的失败原样用，服务器的失败用服务器的原话，其余的用兜底文案。
public func describeBleError(_ error: any Error) -> String {
    (error as? BleError)?.message ?? describeError(error)
}
