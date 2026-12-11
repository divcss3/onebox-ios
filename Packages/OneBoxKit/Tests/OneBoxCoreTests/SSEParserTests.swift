import Foundation
import Testing

@testable import OneBoxCore

/// 事件的文本，`id` 给出时前面带一行 `id:`。
private func event(_ json: String, id: Int? = nil) -> String {
    (id.map { "id: \($0)\n" } ?? "") + "data: \(json)\n\n"
}

@Suite("SSEParser")
struct SSEParserTests {
    @Test("每个事件的 data 载荷按顺序给出，一块里有几个就给几个")
    func deliversEachEventInOrderIncludingSeveralInOneChunk() throws {
        var parser = SSEParser()

        let first = try parser.feed(Data((event(#"{"n":1}"#, id: 1) + event(#"{"n":2}"#, id: 2)).utf8))
        let second = try parser.feed(Data(event(#"{"n":3}"#, id: 3).utf8))

        #expect(first == [#"{"n":1}"#, #"{"n":2}"#])
        #expect(second == [#"{"n":3}"#])
    }

    @Test("事件要等到空行才算完整：块在事件中间断开时先留着")
    func holdsAnEventUntilItsBlankLineArrives() throws {
        var parser = SSEParser()
        let text = event(#"{"n":7}"#)
        let bytes = Array(text.utf8)

        #expect(try parser.feed(Data(bytes[0..<6])) == [])
        #expect(try parser.feed(Data(bytes[6..<(bytes.count - 1)])) == [])
        #expect(try parser.feed(Data(bytes[(bytes.count - 1)...])) == [#"{"n":7}"#])
    }

    @Test("一个多字节字符被切在两块之间，拼回来仍是原样")
    func doesNotBreakAMultiByteCharacterSplitAcrossChunks() throws {
        var parser = SSEParser()
        let bytes = Array(event(#"{"text":"你好，世界"}"#).utf8)
        // 把「你」的三个字节在第二个字节后面切开。
        let cut = Array(#"data: {"text":"你"#.utf8).count - 1

        #expect(try parser.feed(Data(bytes[..<cut])) == [])
        #expect(try parser.feed(Data(bytes[cut...])) == [#"{"text":"你好，世界"}"#])
    }

    @Test("注释行（心跳 `: ping`）、id、event 都不用")
    func skipsCommentsIdAndEventFields() throws {
        var parser = SSEParser()

        let pings = try parser.feed(Data(": ping\n\n".utf8))
        let named = try parser.feed(Data("event: message\nid: 9\ndata: {\"n\":9}\n\n".utf8))

        #expect(pings == [])
        #expect(named == [#"{"n":9}"#])
    }

    @Test("代理把换行改成 CRLF 也认")
    func acceptsCRLFLineEndings() throws {
        var parser = SSEParser()

        #expect(try parser.feed(Data("data: {\"n\":4}\r\n\r\n".utf8)) == [#"{"n":4}"#])
    }

    @Test("CRLF 被切在 \\r 与 \\n 之间时，孤零零结尾的 \\r 留着，等下一块凑成 CRLF")
    func joinsACRLFSplitAcrossChunks() throws {
        var parser = SSEParser()

        #expect(try parser.feed(Data("data: {\"n\":5}\r\n\r".utf8)) == [])
        #expect(try parser.feed(Data("\ndata: {\"n\":6}\r\n\r\n".utf8)) == [#"{"n":5}"#, #"{"n":6}"#])
    }

    @Test("同一个事件的多个 data 行用换行连起来（SSE 的规定）")
    func joinsSeveralDataLinesWithANewline() throws {
        var parser = SSEParser()

        let payloads = try parser.feed(Data("data: {\"n\":\ndata: 5}\n\n".utf8))

        #expect(payloads == ["{\"n\":\n5}"])
    }

    @Test("data: 后面的一个空格可有可无，只去掉这一个")
    func stripsExactlyOneSpaceAfterTheColon() throws {
        var parser = SSEParser()

        let payloads = try parser.feed(Data("data:a\n\ndata: b\n\ndata:  c\n\n".utf8))

        #expect(payloads == ["a", "b", " c"])
    }

    @Test("没有 data 行的事件不产出，空事件之间的空行也不影响")
    func eventsWithoutDataProduceNothing() throws {
        var parser = SSEParser()

        let payloads = try parser.feed(Data("event: ping\n\n\n\ndata: x\n\n".utf8))

        #expect(payloads == ["x"])
    }

    @Test("一直凑不成完整事件的数据超过上限：报实时连接中断，不无限地囤")
    func refusesToBufferWithoutLimit() {
        var parser = SSEParser(limit: 1024)

        #expect(throws: ApiError.self) {
            _ = try parser.feed(Data(repeating: UInt8(ascii: "a"), count: 2048))
        }
    }

    @Test("上限只管没凑成的部分：已经交出去的事件不占额度")
    func theLimitCountsOnlyWhatIsStillPending() throws {
        var parser = SSEParser(limit: 64)
        let payload = String(repeating: "x", count: 40)

        for _ in 0..<10 {
            #expect(try parser.feed(Data("data: \(payload)\n\n".utf8)) == [payload])
        }
    }

    @Test("不合法的 UTF-8 用替换字符顶上，不崩")
    func invalidUTF8DoesNotCrash() throws {
        var parser = SSEParser()
        var bytes = Data("data: ".utf8)
        bytes.append(contentsOf: [0xFF, 0xFE])
        bytes.append(Data("\n\n".utf8))

        let payloads = try parser.feed(bytes)

        #expect(payloads == ["\u{FFFD}\u{FFFD}"])
    }
}
