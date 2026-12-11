import Foundation

/// GateToken 是敲门成功后服务器签出的门禁令牌：十位到期时间（Unix 秒）、一个点、六十四位小写十六进制。
///
/// 到期时间就写在令牌的前缀里，所以只认这一个来源：敲门响应里的 `expires_at` 与续期响应头都不单独存。
/// 与口令一样，打印、插值、`dump` 只看到占位；原文通过 `revealed` 取，用在请求头与钥匙串里。
public struct GateToken: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private static let prefixLength = 10
    private static let hexLength = 64

    private let text: String
    /// expiresAt 是令牌失效的时刻。
    public let expiresAt: Date

    /// init 在形状不对时返回 nil：位数、小写、点的位置、前缀是不是纯数字。形状与 VPS 上 Caddy 放行的规则一致，
    /// 形状不对的令牌发出去只会被 Caddy 直接断开连接，看起来像断网，所以宁可在这里拦下。
    public init?(_ text: String) {
        let bytes = Array(text.utf8)
        let dot = Self.prefixLength
        guard bytes.count == dot + 1 + Self.hexLength, bytes[dot] == UInt8(ascii: "."),
            bytes[..<dot].allSatisfy({ $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }),
            bytes[(dot + 1)...].allSatisfy(Self.isLowerHex),
            let seconds = TimeInterval(String(decoding: bytes[..<dot], as: UTF8.self))
        else { return nil }
        self.text = text
        expiresAt = Date(timeIntervalSince1970: seconds)
    }

    private static func isLowerHex(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f"))
    }

    /// revealed 是令牌原文，请求头 `X-Gate-Token` 的值。
    public var revealed: String { text }

    /// remaining 是到 `now` 还剩多少秒；过期了是负数。
    public func remaining(at now: Date) -> TimeInterval {
        expiresAt.timeIntervalSince(now)
    }

    public var description: String { "GateToken(已隐藏)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
