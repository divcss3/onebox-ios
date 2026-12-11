import Foundation

/// BleLineReader 把一包包到达的通知字节拼成一行行文本，对应 Web 的 `ble/text.ts`。
/// 蓝牙通知只有 20 字节一包，一行 JSON 会被切成好几包，所以按字节攒到换行再整行解码：半个汉字或半行都不会被误解。
public struct BleLineReader: Sendable {
    /// maxLineBytes 是单行最长的字节数：固件最长的一行（带全部记录的 info、record）也不到 200 字节，超过的只能是乱码。
    static let maxLineBytes = 4096

    private var pending: [UInt8] = []
    /// discarding 为真时，丢掉字节直到下一个换行：超长的乱码整行丢掉，后面的好行才不被它污染。
    private var discarding = false

    public init() {}

    /// push 喂进一包字节，返回这一包让哪些整行凑齐了（去掉两端空白，空行不算）。
    public mutating func push(_ data: Data) -> [String] {
        var lines: [String] = []
        for byte in data {
            if byte == 10 {
                let line = discarding ? "" : Self.decode(pending)
                pending.removeAll(keepingCapacity: true)
                discarding = false
                if !line.isEmpty { lines.append(line) }
            } else if !discarding {
                pending.append(byte)
                if pending.count > Self.maxLineBytes {
                    pending.removeAll(keepingCapacity: true)
                    discarding = true
                }
            }
        }
        return lines
    }

    public mutating func reset() {
        pending.removeAll(keepingCapacity: true)
        discarding = false
    }

    private static func decode(_ bytes: [UInt8]) -> String {
        String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
