import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

/// 整理 Codex 持久化的回合与条目：逐条对应 Web `reducer.test.ts` 的 `normalizeTurn` 一组。
struct AgentReducerNormalizeTests {
    @Test("把 Codex 的各种条目整理成界面用的形状")
    func turnsCodexItemsIntoTheShapesThePageShows() throws {
        let raw: JSONValue = [
            "id": "turn-1", "status": "completed", "durationMs": 1500,
            "items": [
                userItem("i1", "看看磁盘"),
                ["type": "reasoning", "id": "i2", "summary": ["先看 df"], "content": ["想了想"]],
                [
                    "type": "commandExecution", "id": "i3", "command": "df -h", "cwd": "/home/onebox",
                    "status": "completed", "aggregatedOutput": "ok\n", "exitCode": 0, "durationMs": 12,
                ],
                [
                    "type": "fileChange", "id": "i4", "status": "completed",
                    "changes": [
                        ["path": "/a", "kind": ["type": "update"], "diff": "@@"],
                        ["path": "/b", "kind": ["type": "update", "move_path": "/c"], "diff": ""],
                        ["path": "/n", "kind": ["type": "add"], "diff": "x"],
                        ["path": "/d", "kind": ["type": "delete"], "diff": ""],
                    ],
                ],
                [
                    "type": "mcpToolCall", "id": "i5", "server": "fs", "tool": "read", "status": "failed",
                    "error": ["message": "没权限"],
                ],
                ["type": "webSearch", "id": "i6", "query": "debian 13 mihomo"],
                ["type": "plan", "id": "i7", "text": "1. 查看\n2. 修改"],
                agentItem("i8", "磁盘用了 40%"),
            ],
        ]

        #expect(
            try normalized(raw)
                == AgentTurn(
                    id: "turn-1", status: .completed,
                    items: [
                        .userMessage(id: "i1", text: "看看磁盘"),
                        .reasoning(AgentReasoning(id: "i2", summary: ["先看 df"], content: ["想了想"])),
                        .command(
                            AgentCommand(
                                id: "i3", command: "df -h", cwd: "/home/onebox", status: .completed, output: "ok\n",
                                truncated: false, exitCode: 0, durationMs: 12)),
                        .fileChange(
                            AgentFileChange(
                                id: "i4", status: .completed,
                                changes: [
                                    AgentFileEdit(path: "/a", kind: .update, diff: "@@"),
                                    AgentFileEdit(path: "/b", kind: .update, movePath: "/c", diff: ""),
                                    AgentFileEdit(path: "/n", kind: .add, diff: "x"),
                                    AgentFileEdit(path: "/d", kind: .delete, diff: ""),
                                ])),
                        .toolCall(AgentToolCall(id: "i5", name: "fs/read", status: .failed, error: "没权限")),
                        .webSearch(id: "i6", query: "debian 13 mihomo"),
                        .plan(id: "i7", text: "1. 查看\n2. 修改"),
                        .agentMessage(id: "i8", text: "磁盘用了 40%"),
                    ], error: nil, durationMs: 1500))
    }

    @Test("动态工具与协作代理的调用只有工具名，没有错误")
    func dynamicToolCallsCarryOnlyTheToolName() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [
                    ["type": "dynamicToolCall", "id": "d", "tool": "lookup", "status": "inProgress"],
                    ["type": "collabAgentToolCall", "id": "c", "tool": "delegate", "status": "completed"],
                ]))

        #expect(
            turn.items == [
                .toolCall(AgentToolCall(id: "d", name: "lookup", status: .inProgress, error: nil)),
                .toolCall(AgentToolCall(id: "c", name: "delegate", status: .completed, error: nil)),
            ])
    }

    @Test("读出回合失败的原因")
    func readsTheReasonATurnFailed() throws {
        let turn = try normalized(
            ["id": "t", "status": "failed", "error": ["message": "模型没有响应"], "items": []])

        #expect(turn.status == .failed)
        #expect(turn.error == "模型没有响应")
    }

    @Test("不认识的状态当作已结束：输入框不能一直锁着")
    func doesNotGetStuckOnAStatusItDoesNotKnow() throws {
        #expect(try normalized(["id": "t", "status": "somethingNew", "items": []]).status == .completed)
        #expect(try normalized(["id": "t", "items": []]).status == .completed)
    }

    @Test("步骤的状态里没有「已中断」：那是整理时补的，服务器送来这个词也当已结束")
    func stepStatusInterruptedIsNotSomethingCodexReports() throws {
        let turn = try normalized(
            rawTurn("t", items: [["type": "commandExecution", "id": "c", "status": "interrupted"]]))

        guard case .command(let command) = turn.items[0] else { throw WrongItem(expected: "命令") }
        #expect(command.status == .completed)
    }

    @Test("用户消息里的文字段拼起来，其他输入用占位代替")
    func joinsTheTextPartsOfAUserMessageAndShowsOtherInputsAsAPlaceholder() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [
                    [
                        "type": "userMessage", "id": "u",
                        "content": [
                            ["type": "text", "text": "第一段"], ["type": "image", "url": "x"],
                            ["type": "text", "text": "第二段"],
                        ],
                    ]
                ]))

        #expect(turn.items == [.userMessage(id: "u", text: "第一段\n[附件]\n第二段")])
    }

    @Test("没见过的条目类型显示成一行提示，而不是凭空消失")
    func showsAnItemTypeItHasNeverSeenAsAOneLineNotice() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [["type": "contextCompaction", "id": "c"], ["type": "brandNewThing", "id": "n"]]))

        #expect(
            turn.items == [
                .notice(id: "c", text: "已整理对话上下文"),
                .notice(id: "n", text: "（brandNewThing）"),
            ])
    }

    @Test("条目缺字段也不出错")
    func survivesItemsWithMissingFields() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [
                    ["type": "commandExecution", "id": "c"], ["type": "reasoning", "id": "r"],
                    ["type": "fileChange", "id": "f"], ["type": "agentMessage", "id": "a"],
                ]))

        #expect(
            turn.items == [
                .command(
                    AgentCommand(
                        id: "c", command: "", cwd: "", status: .completed, output: "", truncated: false, exitCode: nil,
                        durationMs: nil)),
                .reasoning(AgentReasoning(id: "r", summary: [], content: [])),
                .fileChange(AgentFileChange(id: "f", status: .completed, changes: [])),
                .agentMessage(id: "a", text: ""),
            ])
    }

    @Test("字段类型不对也不出错：数字不是数字、文字不是文字都当没有")
    func fieldsOfTheWrongTypeAreTreatedAsMissing() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [
                    [
                        "type": "commandExecution", "id": "c", "command": 7, "cwd": ["x"], "status": 3,
                        "aggregatedOutput": 9, "exitCode": "0", "durationMs": "12",
                    ],
                    ["type": "reasoning", "id": "r", "summary": ["一", 2, "三", nil], "content": "不是数组"],
                    ["type": "agentMessage", "id": "a", "text": ["x"]],
                ]))

        #expect(
            turn.items == [
                .command(AgentCommand(id: "c", status: .completed)),
                .reasoning(AgentReasoning(id: "r", summary: ["一", "三"], content: [])),
                .agentMessage(id: "a", text: ""),
            ])
    }

    @Test("没有 id 或 type 的条目认不出是什么，整理时略过；没有 id 的回合也是")
    func itemsAndTurnsThatCannotBeIdentifiedAreSkipped() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [["type": "agentMessage"], ["id": "x"], agentItem("keep", "留下"), "not an object", nil]))

        #expect(turn.items == [.agentMessage(id: "keep", text: "留下")])
        #expect(AgentReducer.normalizeTurn(["status": "completed", "items": []]) == nil)
        #expect(AgentReducer.normalizeTurn("not an object") == nil)
    }

    // 其余的测试都拿这个常量当尺子，它自己得钉住；改动它要与 Web 的 `reducer.ts` 一起改。
    @Test("上限与 Web 一致：命令输出留末尾 256 KiB（UTF-16 码元），推理分段不超过 64 个")
    func theLimitsAreTheSameAsOnTheWebPage() {
        #expect(AgentReducer.maxOutputChars == 256 * 1024)
        #expect(AgentReducer.maxPartIndex == 64)
    }

    @Test("太长的命令输出只留末尾，并说明被截过")
    func keepsTheTailOfACommandOutputThatIsTooLongAndSaysItWasCut() throws {
        let huge = String(repeating: "a", count: AgentReducer.maxOutputChars) + "END"
        let turn = try normalized(
            rawTurn("t", items: [["type": "commandExecution", "id": "c", "aggregatedOutput": .string(huge)]]))

        guard case .command(let command) = turn.items[0] else { throw WrongItem(expected: "命令") }
        #expect(command.truncated)
        #expect(command.output.utf16.count == AgentReducer.maxOutputChars)
        #expect(command.output.hasSuffix("END"))
    }

    @Test("刚好是上限的输出不算截过")
    func anOutputExactlyAtTheLimitIsNotCut() throws {
        let exact = String(repeating: "a", count: AgentReducer.maxOutputChars)
        let turn = try normalized(
            rawTurn("t", items: [["type": "commandExecution", "id": "c", "aggregatedOutput": .string(exact)]]))

        guard case .command(let command) = turn.items[0] else { throw WrongItem(expected: "命令") }
        #expect(!command.truncated)
        #expect(command.output == exact)
    }

    @Test("按 UTF-16 码元算长度：中文每字一个码元，不会被当成三个")
    func lengthIsCountedInUTF16UnitsLikeTheWeb() throws {
        // 每个汉字在 UTF-8 里占三个字节：按字节数算会误判成超限。
        let text = String(repeating: "汉", count: AgentReducer.maxOutputChars)
        let turn = try normalized(
            rawTurn("t", items: [["type": "commandExecution", "id": "c", "aggregatedOutput": .string(text)]]))

        guard case .command(let command) = turn.items[0] else { throw WrongItem(expected: "命令") }
        #expect(!command.truncated)
        #expect(command.output == text)
    }

    @Test("截断的起点落在一对代理字符中间时再丢一个，免得开头是半个字符")
    func doesNotStartInTheMiddleOfASurrogatePair() throws {
        // 「😀」是两个码元。总长比上限多 3，所以保留末尾 maxOutputChars 个码元时，起点正好落在表情的第二个码元（低位代理）上。
        let output = "aa" + "😀" + String(repeating: "b", count: AgentReducer.maxOutputChars - 1)
        let (kept, cut) = AgentReducer.tail(output)

        #expect(cut)
        // 起点是低位代理，连它一起丢掉：留下的是上限少一个码元，全是普通字符，没有半个表情。
        #expect(kept.utf16.count == AgentReducer.maxOutputChars - 1)
        #expect(kept.allSatisfy { $0 == "b" })
    }

    @Test("起点没有落在代理字符中间时不多丢")
    func doesNotDropAnythingElseWhenTheCutIsClean() {
        let output = "bbb" + String(repeating: "a", count: AgentReducer.maxOutputChars)
        let (kept, cut) = AgentReducer.tail(output)

        #expect(cut)
        #expect(kept.utf16.count == AgentReducer.maxOutputChars)
        #expect(kept.allSatisfy { $0 == "a" })
    }

    @Test("服务器自己标过输出被截了，原样保留")
    func keepsTheServersOwnMarkThatItAlreadyCutTheOutput() throws {
        let turn = try normalized(
            rawTurn(
                "t",
                items: [
                    [
                        "type": "commandExecution", "id": "c", "aggregatedOutput": "tail", "outputTruncated": true,
                    ]
                ]))

        guard case .command(let command) = turn.items[0] else { throw WrongItem(expected: "命令") }
        #expect(command.truncated)
        #expect(command.output == "tail")
    }
}
