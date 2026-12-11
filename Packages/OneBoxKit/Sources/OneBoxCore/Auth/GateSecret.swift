/// GateSecret 是敲门口令（后端的 `auth.gate_secret`）：24 位，只含字母、数字、下划线与短横线。
///
/// 它是一把钥匙：只存钥匙串，只在敲门时发给服务器。打印、插值、`dump` 都只看到占位，
/// 免得它被日志与崩溃报告带出去；要原文必须显式调 `revealed`，读代码时一眼就能数出哪几处在用它。
public struct GateSecret: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable
{
    /// length 与后端 `config.GateSecretLength` 一致，`scripts/ios-contract.test.mjs` 守着。
    public static let length = 24

    private let text: String

    /// init 在长度或字符不合规则时返回 nil。
    public init?(_ text: String) {
        let bytes = text.utf8
        guard bytes.count == Self.length, bytes.allSatisfy(Self.isAllowed) else { return nil }
        self.text = text
    }

    /// isAllowed 与后端 `isSecretShaped` 同一个字符集：A-Z a-z 0-9 _ -。
    private static func isAllowed(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "-"):
            true
        default:
            false
        }
    }

    /// revealed 是口令原文，只有敲门请求与钥匙串读写该用它。
    public var revealed: String { text }

    public var description: String { "GateSecret(已隐藏)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
