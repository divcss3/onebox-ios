import Foundation

/// SSEParser 把事件流的字节块拆成一个个事件的 `data:` 载荷，口径与 Web 的 `stream.ts` 一致：
/// 只认 `data:` 行（注释行如心跳 `: ping`，以及 `id:`、`event:` 都不用，续传的位置由调用方按事件里的序号自己记）；
/// 事件以空行结尾；同一事件的多个 `data:` 行用换行连起来；`data:` 后的一个空格可有可无。
///
/// 按字节处理：块的边界可能落在多字节字符或 CRLF 的中间，等事件完整了再整体按 UTF-8 解码。
struct SSEParser {
    /// limit 是尚未凑成完整事件的字节数上限；服务器或代理出了问题、一直不发空行时，不让内存无限涨。
    /// 事件之间有空行，正常的事件再大也远小于它。
    static let defaultLimit = 16 * 1024 * 1024

    private var buffer = Data()
    private let limit: Int

    init(limit: Int = SSEParser.defaultLimit) {
        self.limit = limit
    }

    /// feed 喂进一块字节，返回其中已经完整的事件的载荷（按先后）。
    mutating func feed(_ chunk: Data) throws -> [String] {
        buffer.append(chunk)
        // 代理可能把换行改写成 CRLF；孤零零结尾的 CR 留着，等下一块来了凑成 CRLF 再处理。
        buffer = Self.normalisingCRLF(buffer)

        var payloads: [String] = []
        var start = buffer.startIndex
        while let end = Self.blankLine(in: buffer, from: start) {
            if let payload = Self.payload(of: buffer[start..<end]) { payloads.append(payload) }
            start = end + 2
        }
        buffer = Data(buffer[start...])

        if buffer.count > limit { throw ApiError(status: 0, message: Messages.streamBroken) }
        return payloads
    }

    /// normalisingCRLF 把 CRLF 换成 LF；单独的 CR 保持原样。
    private static func normalisingCRLF(_ data: Data) -> Data {
        guard data.contains(0x0D) else { return data }
        var result = Data()
        result.reserveCapacity(data.count)
        var index = data.startIndex
        while index < data.endIndex {
            let byte = data[index]
            let next = data.index(after: index)
            if byte == 0x0D, next < data.endIndex, data[next] == 0x0A {
                index = next
                continue
            }
            result.append(byte)
            index = next
        }
        return result
    }

    /// blankLine 找 `start` 之后的第一个空行（两个连续的 LF），返回它第一个 LF 的位置。
    private static func blankLine(in data: Data, from start: Data.Index) -> Data.Index? {
        var index = start
        while index < data.endIndex {
            let next = data.index(after: index)
            if data[index] == 0x0A, next < data.endIndex, data[next] == 0x0A { return index }
            index = next
        }
        return nil
    }

    /// payload 取一个事件块里所有 `data:` 行，用换行连起来；一行也没有就返回 nil。
    private static func payload(of block: Data) -> String? {
        var lines: [String] = []
        for line in String(decoding: block, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false) {
            guard line.hasPrefix("data:") else { continue }
            let value = line.dropFirst("data:".count)
            lines.append(String(value.hasPrefix(" ") ? value.dropFirst() : value))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
