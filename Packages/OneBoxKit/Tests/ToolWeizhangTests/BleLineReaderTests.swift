import Foundation
import Testing

@testable import ToolWeizhang

/// 蓝牙通知只有 20 字节一包：一行 JSON 会被切成好几包，这里证明拼回整行时不丢、不错，也不被乱码拖垮。
struct BleLineReaderTests {
    private func push(_ reader: inout BleLineReader, _ text: String) -> [String] {
        reader.push(Data(text.utf8))
    }

    @Test("一行被切成几包：凑齐换行才交出整行")
    func joinsChunksIntoALine() {
        var reader = BleLineReader()
        #expect(push(&reader, #"{"type":"ac"#).isEmpty)
        #expect(push(&reader, #"k","cmd":"list"}"#).isEmpty)
        #expect(push(&reader, "\n") == [#"{"type":"ack","cmd":"list"}"#])
    }

    @Test("一包里有好几行：全部交出，顺序不变，空行不算")
    func splitsSeveralLines() {
        var reader = BleLineReader()
        #expect(push(&reader, "a\n\nb\r\nc\n") == ["a", "b", "c"])
    }

    @Test("汉字被切在两包中间：按字节攒齐再解码，不会变成乱码")
    func multibyteCharacterAcrossChunks() {
        var reader = BleLineReader()
        let bytes = Array("时间未知\n".utf8)
        // 第一个汉字的 3 个字节只来了前 2 个。
        #expect(reader.push(Data(bytes[0..<2])).isEmpty)
        #expect(reader.push(Data(bytes[2...])) == ["时间未知"])
    }

    @Test("两端的空白去掉")
    func trimsWhitespace() {
        var reader = BleLineReader()
        #expect(push(&reader, "  hello \t\n") == ["hello"])
    }

    @Test("超长的一行（乱码）整行丢掉，下一行好的照常交出")
    func overlongLineIsDiscarded() {
        var reader = BleLineReader()
        let garbage = String(repeating: "x", count: BleLineReader.maxLineBytes + 10)
        #expect(push(&reader, garbage).isEmpty)
        // 乱码的后半截与它的换行都被丢掉。
        #expect(push(&reader, "yyyy\nok\n") == ["ok"])
    }

    @Test("刚好是上限的一行还是好的")
    func lineAtTheLimitIsKept() {
        var reader = BleLineReader()
        let line = String(repeating: "x", count: BleLineReader.maxLineBytes)
        #expect(push(&reader, line + "\n") == [line])
    }

    @Test("上限与 Web 一致：4096 字节，多一个字节整行丢掉，后面的好行照常交出")
    func limitMatchesTheWeb() {
        #expect(BleLineReader.maxLineBytes == 4096)
        var reader = BleLineReader()
        let kept = String(repeating: "x", count: 4096)
        let dropped = String(repeating: "x", count: 4097)
        #expect(push(&reader, kept + "\n" + dropped + "\nok\n") == [kept, "ok"])
    }

    @Test("reset 丢掉攒着的半行")
    func resetDropsThePartialLine() {
        var reader = BleLineReader()
        #expect(push(&reader, "half").isEmpty)
        reader.reset()
        #expect(push(&reader, "new\n") == ["new"])
    }
}
