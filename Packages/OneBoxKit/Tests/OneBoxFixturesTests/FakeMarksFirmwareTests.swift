import Foundation
import Testing

@testable import OneBoxFixtures

/// 假固件是测手机端蓝牙流程的「对面」：它自己要先跟固件的真实行为对得上，手机端的测试才有意义。
/// 这里的写法一条条对着 `extrnal/weizhang/src/main.cpp` 的 `handleCommand` 与 `scripts/weizhang-minapp-fakes.mjs`。
@MainActor
struct FakeMarksFirmwareTests {
    private let base = 1_796_695_200_000

    private func command(_ cmd: String, _ fields: String = "", auth: String = "fixture-ble-token") -> String {
        #"{"auth":"\#(auth)","cmd":"\#(cmd)"\#(fields)}"#
    }

    private func records(_ count: Int) -> [FakeMarksFirmware.Record] {
        (1...count).map { .init(id: $0, epochMs: base + $0 * 1000) }
    }

    @Test("读列表：先是设备的描述，再是总数，一条条记录，最后是结束；键按字母序")
    func listReply() {
        let firmware = FakeMarksFirmware(records: records(2))
        #expect(
            firmware.handle(line: command("list")) == [
                #"{"capacity":100,"clockSynced":true,"count":2,"deviceId":"AA:BB:CC:DD:EE:FF","full":false,"type":"info"}"#,
                #"{"count":2,"type":"listStart"}"#,
                #"{"epochMs":1796695201000,"id":1,"source":"RF","type":"record"}"#,
                #"{"epochMs":1796695202000,"id":2,"source":"RF","type":"record"}"#,
                #"{"count":2,"type":"listEnd"}"#,
            ])
    }

    @Test("口令不对：回 AUTH_FAILED，什么也不动；命令照样记下（去掉口令）")
    func wrongPasscode() {
        let firmware = FakeMarksFirmware(records: records(2))
        #expect(
            firmware.handle(line: command("clear", auth: "wrong")) == [#"{"code":"AUTH_FAILED","type":"error"}"#])
        #expect(firmware.records.count == 2)
        #expect(firmware.commandLog == [#"{"cmd":"clear"}"#])
        #expect(!firmware.commandLog.joined().contains("wrong"))
    }

    @Test("看不懂的：不是 JSON、没有 cmd、不认识的命令（包括 cloud）都回 BAD_CMD；口令都不会被拿去验")
    func badCommands() {
        let firmware = FakeMarksFirmware(records: records(1))
        let bad = [#"{"code":"BAD_CMD","type":"error"}"#]
        #expect(firmware.handle(line: "not json") == bad)
        #expect(firmware.handle(line: #"{"auth":"fixture-ble-token"}"#) == bad)
        #expect(firmware.handle(line: command("cloud")) == bad)
        #expect(firmware.handle(line: command("reboot")) == bad)
    }

    @Test("对时：回 ack 与描述；没有时钟时按下的记录据此补出时间；没带时间的是 BAD_CMD")
    func syncTime() {
        let firmware = FakeMarksFirmware(
            clockSynced: false, records: [.init(id: 1, epochMs: 0, uptimeAgoMs: 5000), .init(id: 2, epochMs: 0)])
        #expect(firmware.handle(line: command("syncTime")) == [#"{"code":"BAD_CMD","type":"error"}"#])
        let reply = firmware.handle(line: command("syncTime", #","epochMs":1796695200000"#))
        #expect(reply.first == #"{"cmd":"syncTime","type":"ack"}"#)
        #expect(reply.last?.contains(#""clockSynced":true"#) == true)
        // 有「多久之前按的」的补出来了，没有的仍然未知。
        #expect(firmware.records.map(\.epochMs) == [1_796_695_195_000, 0])
    }

    @Test("按编号删：回删掉了几条；一次最多 40 个、编号不是整数都是 BAD_CMD；写存储失败回 SAVE_FAILED")
    func deleteRules() {
        let firmware = FakeMarksFirmware(records: records(3))
        let ok = firmware.handle(line: command("delete", #","ids":[1,3,99]"#))
        #expect(ok.first == #"{"cmd":"delete","removed":2,"type":"ack"}"#)
        #expect(firmware.records.map(\.id) == [2])

        let tooMany = (1...41).map(String.init).joined(separator: ",")
        #expect(
            firmware.handle(line: command("delete", #","ids":[\#(tooMany)]"#)) == [
                #"{"code":"BAD_CMD","type":"error"}"#
            ])
        #expect(
            firmware.handle(line: command("delete", #","ids":["2"]"#)) == [#"{"code":"BAD_CMD","type":"error"}"#])
        #expect(firmware.handle(line: command("delete")) == [#"{"code":"BAD_CMD","type":"error"}"#])
        #expect(firmware.records.map(\.id) == [2])

        firmware.failsWrites = true
        #expect(
            firmware.handle(line: command("delete", #","ids":[2]"#)) == [#"{"code":"SAVE_FAILED","type":"error"}"#])
        #expect(firmware.records.map(\.id) == [2])
    }

    @Test("清空：带 upToId 只清到它，不带就全清")
    func clearRules() {
        let firmware = FakeMarksFirmware(records: records(4))
        let partial = firmware.handle(line: command("clear", #","upToId":2"#))
        #expect(partial.first == #"{"cmd":"clear","removed":2,"type":"ack"}"#)
        #expect(firmware.records.map(\.id) == [3, 4])
        let all = firmware.handle(line: command("clear"))
        #expect(all.first == #"{"cmd":"clear","type":"ack"}"#)
        #expect(firmware.records.isEmpty)
    }

    @Test("遥控器按下：存下一条（编号接着往后）并推事件；存满了只推 FULL")
    func press() {
        let firmware = FakeMarksFirmware(capacity: 2, records: records(1))
        let first = FakeMarksFirmware.notifications(for: [
            #"{"epochMs":1796695260000,"event":"recorded","id":2,"source":"RF","type":"event"}"#,
            #"{"capacity":2,"clockSynced":true,"count":2,"deviceId":"AA:BB:CC:DD:EE:FF","full":true,"type":"info"}"#,
        ])
        #expect(firmware.press(epochMs: 1_796_695_260_000) == first)
        #expect(firmware.records.map(\.id) == [1, 2])
        let full = FakeMarksFirmware.notifications(for: [
            #"{"code":"FULL","type":"error"}"#,
            #"{"capacity":2,"clockSynced":true,"count":2,"deviceId":"AA:BB:CC:DD:EE:FF","full":true,"type":"info"}"#,
        ])
        #expect(firmware.press(epochMs: 1) == full)
        #expect(firmware.records.count == 2)
    }

    @Test("设备没有时钟时按下的，时间是 0（未知）")
    func pressWithoutAClock() {
        let firmware = FakeMarksFirmware(clockSynced: false)
        _ = firmware.press()
        #expect(firmware.records.map(\.epochMs) == [0])
    }

    // MARK: 链路

    @Test("通知切成 20 字节一包：每行末尾加换行，一行可以跨好几包")
    func notificationChunks() {
        let line = String(repeating: "a", count: 45)
        let chunks = FakeMarksFirmware.notifications(for: [line, "b"])
        #expect(chunks.map(\.count) == [20, 20, 6, 2])
        #expect(chunks.reduce(Data(), +) == Data((line + "\nb\n").utf8))
    }

    @Test("收字节：凑满一行才执行；一包里有几行就执行几行；半行留着等下一包")
    func receiveAssemblesLines() {
        let firmware = FakeMarksFirmware(records: records(1))
        let bytes = Array((command("list") + "\n").utf8)
        // 切成 7 字节一包喂进去：前面的包都没有回应。
        var replies: [Data] = []
        for start in stride(from: 0, to: bytes.count, by: 7) {
            replies += firmware.receive(Data(bytes[start..<min(start + 7, bytes.count)]))
        }
        let text = String(decoding: replies.reduce(Data(), +), as: UTF8.self)
        #expect(text.split(separator: "\n").count == 4)
        #expect(firmware.commandLog.count == 1)
        #expect(replies.allSatisfy { $0.count <= 20 })

        // 两条命令在同一包里。
        let twice = Data((command("syncTime", #","epochMs":1"#) + "\n" + command("list") + "\n").utf8)
        _ = firmware.receive(twice)
        #expect(firmware.commandLog.count == 3)
    }
}
