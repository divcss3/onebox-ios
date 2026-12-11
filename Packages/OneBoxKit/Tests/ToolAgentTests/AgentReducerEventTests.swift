import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

/// 事件一条条用到回合上：逐条对应 Web `reducer.test.ts` 的 `applyEvents` 各组。
struct AgentReducerEventTests {
    private func apply(_ turns: [AgentTurn], _ events: AgentStreamEvent...) -> [AgentTurn] {
        AgentReducer.applyEvents(turns, events)
    }

    private func command(_ turn: AgentTurn, at index: Int = 0) throws -> AgentCommand {
        let item = try #require(turn.items.indices.contains(index) ? turn.items[index] : nil)
        let found: AgentCommand? = if case .command(let command) = item { command } else { nil }
        return try #require(found)
    }

    // MARK: 一个回合的经过

    @Test("只凭事件，一项一项搭出整个回合")
    func buildsTheWholeTurnItemByItemFromTheEventsAlone() throws {
        let turns = apply(
            [], turnStarted("turn-1"), itemStarted("turn-1", userItem("u1", "你好")),
            itemCompleted("turn-1", userItem("u1", "你好")), itemStarted("turn-1", agentItem("a1", "")),
            agentDelta("turn-1", "a1", "你"), agentDelta("turn-1", "a1", "好呀"))

        #expect(
            try only(turns)
                == AgentTurn(
                    id: "turn-1", status: .inProgress,
                    items: [.userMessage(id: "u1", text: "你好"), .agentMessage(id: "a1", text: "你好呀")]))
    }

    @Test("条目完成时，用定稿换掉流式拼出的草稿")
    func replacesTheStreamedTextWithTheFinalTextWhenTheItemCompletes() throws {
        let turns = apply(
            [], turnStarted("t"), itemStarted("t", agentItem("a", "")), agentDelta("t", "a", "草稿"),
            itemCompleted("t", agentItem("a", "定稿")))

        #expect(try only(turns).items == [.agentMessage(id: "a", text: "定稿")])
    }

    @Test("回合结束时记下最终状态、耗时与原因")
    func finishesTheTurnWithItsFinalStatusDurationAndReason() throws {
        let turns = apply(
            [], turnStarted("t"),
            turnCompleted("t", status: "failed", extra: ["durationMs": 900, "error": ["message": "额度用完了"]]))

        let turn = try only(turns)
        #expect(turn.status == .failed)
        #expect(turn.error == "额度用完了")
        #expect(turn.durationMs == 900)
    }

    @Test("完成事件不带条目时，保留已经搭好的")
    func keepsTheItemsItHasBuiltWhenTheCompletionEventArrivesWithoutThem() throws {
        let turns = apply([], turnStarted("t"), itemCompleted("t", agentItem("a", "结论")), turnCompleted("t"))

        #expect(try only(turns).items == [.agentMessage(id: "a", text: "结论")])
        #expect(try only(turns).status == .completed)
    }

    @Test("缓冲里什么条目都没有时，用完成事件自己带的")
    func usesTheItemsTheCompletionEventCarriesWhenNothingWasBuilt() throws {
        let turns = apply(
            [], turnStarted("t"),
            turnCompleted("t", extra: ["items": [agentItem("a", "带来的"), userItem("u", "问题")]]))

        #expect(try only(turns).items == [.agentMessage(id: "a", text: "带来的"), .userMessage(id: "u", text: "问题")])
    }

    @Test("被中断的回合标成已中断")
    func marksAnInterruptedTurnAsSuch() throws {
        #expect(try only(apply([], turnStarted("t"), turnCompleted("t", status: "interrupted"))).status == .interrupted)
    }

    // 事件序取自真实的 Codex：命令只有 item/started，紧跟着就是 turn/completed（interrupted），没有 item/completed。
    @Test("回合结束之后，不再把步骤显示成运行中：中断时服务器不会补发步骤的结束")
    func stopsShowingAStepAsRunningOnceItsTurnIsOver() throws {
        let turns = apply(
            [], turnStarted("t"),
            itemStarted(
                "t",
                ["type": "commandExecution", "id": "c", "command": "sleep 120", "cwd": "/w", "status": "inProgress"]),
            itemStarted("t", ["type": "fileChange", "id": "f", "status": "inProgress", "changes": []]),
            itemStarted("t", ["type": "mcpToolCall", "id": "m", "server": "s", "tool": "x", "status": "inProgress"]),
            turnCompleted("t", status: "interrupted"))

        let items = try only(turns).items
        guard case .command(let command) = items[0], case .fileChange(let change) = items[1],
            case .toolCall(let call) = items[2]
        else { throw WrongItem(expected: "命令、文件修改与工具调用") }
        #expect(command.status == .interrupted)
        #expect(change.status == .interrupted)
        #expect(call.status == .interrupted)
    }

    @Test("回合以失败或完成收场时也一样：结束了的回合里没有东西还在跑", arguments: ["failed", "completed"])
    func doesTheSameWhenTheTurnEndsInAnyStatus(status: String) throws {
        let turns = apply(
            [], turnStarted("t"),
            itemStarted(
                "t",
                ["type": "commandExecution", "id": "c", "command": "sleep 120", "cwd": "/w", "status": "inProgress"]),
            turnCompleted("t", status: status))

        #expect(try command(try only(turns)).status == .interrupted)
    }

    @Test("已经结束的步骤保持它结束时的样子，一个字段都不动")
    func leavesTheStepsThatDidEndExactlyAsTheyEnded() throws {
        let before = apply(
            [], turnStarted("t"),
            itemCompleted(
                "t",
                [
                    "type": "commandExecution", "id": "ok", "command": "true", "cwd": "/w", "status": "completed",
                    "exitCode": 0, "durationMs": 5,
                ]),
            itemCompleted(
                "t",
                [
                    "type": "commandExecution", "id": "bad", "command": "false", "cwd": "/w", "status": "failed",
                    "exitCode": 1, "durationMs": 5,
                ]), itemCompleted("t", agentItem("a", "好了")))
        let after = apply(before, turnCompleted("t"))

        #expect(try only(after).items == only(before).items)
    }

    @Test("只靠增量出现的条目也要建出来：开头漏收时会这样")
    func createsAnItemThatOnlyEverShowsUpThroughDeltas() throws {
        let turns = apply([], turnStarted("t"), agentDelta("t", "late", "半截"))

        #expect(try only(turns).items == [.agentMessage(id: "late", text: "半截")])
    }

    @Test("回合的开始没收到、只收到它的事件时，把回合建出来：缓冲不完整时会这样")
    func createsTheTurnWhenEventsForItArriveWithoutItsStart() throws {
        let turns = apply([], itemStarted("t", agentItem("a", "")), agentDelta("t", "a", "后半段"))

        let turn = try only(turns)
        #expect(turn.id == "t")
        #expect(turn.status == .inProgress)
        #expect(turn.items == [.agentMessage(id: "a", text: "后半段")])
    }

    @Test("同一个编号的回合重新开始就整个换掉，发送时先放进去的临时回合才不会重复")
    func restartsATurnThatIsBegunAgainUnderTheSameID() throws {
        let optimistic = AgentTurn(id: "t", status: .inProgress, items: [.userMessage(id: "local", text: "你好")])

        let turns = apply([optimistic], turnStarted("t"), itemStarted("t", userItem("u1", "你好")))

        #expect(try only(turns).items == [.userMessage(id: "u1", text: "你好")])
    }

    @Test("回合按开始的先后排，更早的不动")
    func keepsTurnsInTheOrderTheyBeganAndLeavesEarlierOnesAlone() {
        let before = apply([], turnStarted("a"), turnCompleted("a"))
        let after = apply(before, turnStarted("b"))

        #expect(after.map(\.id) == ["a", "b"])
        #expect(after[0] == before[0])
    }

    @Test("不认识的事件方法忽略")
    func ignoresMethodsItDoesNotKnow() {
        let before = apply([], turnStarted("t"))

        #expect(apply(before, event("thread/tokenUsage/updated", ["turnId": "t"]), event("somethingNew")) == before)
    }

    // MARK: 推理、命令与计划

    @Test("推理的摘要按下标分段，服务器说开新的一段才开")
    func buildsReasoningSummaryPartsByIndex() throws {
        let turns = apply(
            [], turnStarted("t"),
            itemStarted("t", ["type": "reasoning", "id": "r", "summary": [], "content": []]),
            event("item/reasoning/summaryPartAdded", ["turnId": "t", "itemId": "r", "summaryIndex": 0]),
            event(
                "item/reasoning/summaryTextDelta",
                ["turnId": "t", "itemId": "r", "summaryIndex": 0, "delta": "先看"]),
            event(
                "item/reasoning/summaryTextDelta",
                ["turnId": "t", "itemId": "r", "summaryIndex": 0, "delta": "磁盘"]),
            event("item/reasoning/summaryPartAdded", ["turnId": "t", "itemId": "r", "summaryIndex": 1]),
            event(
                "item/reasoning/summaryTextDelta",
                ["turnId": "t", "itemId": "r", "summaryIndex": 1, "delta": "再看内存"]),
            event(
                "item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": 0, "delta": "原始思路"]))

        #expect(
            try only(turns).items == [
                .reasoning(AgentReasoning(id: "r", summary: ["先看磁盘", "再看内存"], content: ["原始思路"]))
            ])
    }

    @Test("没宣布过的推理分段来了增量也不丢，前面的空段补空串")
    func doesNotLoseAReasoningDeltaWhosePartWasNeverAnnounced() throws {
        let turns = apply(
            [], turnStarted("t"),
            event("item/reasoning/summaryTextDelta", ["turnId": "t", "itemId": "r", "summaryIndex": 2, "delta": "孤零零"]))

        #expect(
            try only(turns).items == [.reasoning(AgentReasoning(id: "r", summary: ["", "", "孤零零"], content: []))])
    }

    @Test("大得不像真的分段号直接忽略，不为它建一个那么长的数组")
    func ignoresAReasoningPartNumberTooLargeToBeReal() throws {
        let turns = apply(
            [], turnStarted("t"),
            itemStarted("t", ["type": "reasoning", "id": "r", "summary": [], "content": []]),
            event(
                "item/reasoning/summaryTextDelta",
                ["turnId": "t", "itemId": "r", "summaryIndex": 1_000_000, "delta": "恶意"]),
            event("item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": -1, "delta": "恶意"]),
            event("item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": 0.5, "delta": "恶意"]),
            event("item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": "0", "delta": "恶意"]))

        #expect(try only(turns).items == [.reasoning(AgentReasoning(id: "r", summary: [], content: []))])
    }

    @Test("分段号恰好在上限内（63）照常收，到上限（64）就不收")
    func thePartIndexLimitIsExclusive() throws {
        let accepted = apply(
            [], turnStarted("t"),
            event("item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": 63, "delta": "x"]))
        let refused = apply(
            [], turnStarted("t"),
            event("item/reasoning/textDelta", ["turnId": "t", "itemId": "r", "contentIndex": 64, "delta": "x"]))

        guard case .reasoning(let reasoning) = try only(accepted).items[0] else { throw WrongItem(expected: "推理") }
        #expect(reasoning.content.count == 64)
        #expect(reasoning.content[63] == "x")
        #expect(try only(refused).items.isEmpty)
    }

    @Test("命令的输出边来边接，最后以完成时的结果为准")
    func appendsCommandOutputAsItArrivesAndSettlesOnTheFinalResult() throws {
        let running = apply(
            [], turnStarted("t"),
            itemStarted(
                "t",
                [
                    "type": "commandExecution", "id": "c", "command": "make", "cwd": "/src", "status": "inProgress",
                    "aggregatedOutput": nil, "exitCode": nil,
                ]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": "building…\n"]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": "done\n"]))

        let live = try command(try only(running))
        #expect(live.status == .inProgress)
        #expect(live.output == "building…\ndone\n")
        #expect(live.exitCode == nil)

        let finished = apply(
            running,
            itemCompleted(
                "t",
                [
                    "type": "commandExecution", "id": "c", "command": "make", "cwd": "/src", "status": "completed",
                    "aggregatedOutput": "building…\ndone\n", "exitCode": 0, "durationMs": 800,
                ]))

        let done = try command(try only(finished))
        #expect(done.status == .completed)
        #expect(done.exitCode == 0)
        #expect(done.durationMs == 800)
        #expect(done.output == "building…\ndone\n")
    }

    @Test("增量落到种类不对的条目上时不动它")
    func aDeltaNeverLandsOnAnItemOfAnotherKind() throws {
        let before = apply([], turnStarted("t"), itemStarted("t", agentItem("a", "回答")))

        let after = apply(
            before, event("item/plan/delta", ["turnId": "t", "itemId": "a", "delta": "计划"]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "a", "delta": "输出"]),
            event(
                "item/reasoning/textDelta", ["turnId": "t", "itemId": "a", "contentIndex": 0, "delta": "推理"]))

        #expect(after == before)
    }

    @Test("增量缺回合号或条目号时忽略")
    func deltasWithoutTheirIDsAreIgnored() {
        let before = apply([], turnStarted("t"))

        let after = apply(
            before, event("item/agentMessage/delta", ["itemId": "a", "delta": "x"]),
            event("item/agentMessage/delta", ["turnId": "t", "delta": "x"]),
            event("item/agentMessage/delta", ["turnId": 7, "itemId": "a", "delta": "x"]))

        #expect(after == before)
    }

    @Test("回答的增量落到命令上也不动它")
    func anAnswerDeltaDoesNotLandOnACommand() throws {
        let turns = apply(
            [], turnStarted("t"),
            itemStarted("t", ["type": "commandExecution", "id": "c", "command": "ls", "status": "inProgress"]),
            agentDelta("t", "c", "不该出现"))

        let items = try only(turns).items
        #expect(items.count == 1)
        #expect(try command(try only(turns)).output == "")
        #expect(items[0].text == "")
    }

    @Test("命令的输出长过上限时只留末尾，并说明被截过")
    func keepsOnlyTheTailOfACommandOutputThatGrowsPastTheCap() throws {
        let first = String(repeating: "x", count: AgentReducer.maxOutputChars - 2)
        let turns = apply(
            [], turnStarted("t"),
            itemStarted("t", ["type": "commandExecution", "id": "c", "command": "yes", "status": "inProgress"]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": .string(first)]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": "TAIL-END"]))

        let live = try command(try only(turns))
        #expect(live.truncated)
        #expect(live.output.utf16.count == AgentReducer.maxOutputChars)
        #expect(live.output.hasSuffix("TAIL-END"))
    }

    @Test("截过一次就一直记着截过，之后的增量没超限也一样")
    func onceCutItStaysMarkedAsCut() throws {
        let huge = String(repeating: "x", count: AgentReducer.maxOutputChars + 5)
        let turns = apply(
            [], turnStarted("t"),
            itemStarted("t", ["type": "commandExecution", "id": "c", "status": "inProgress"]),
            event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": .string(huge)]))
        let later = apply(
            turns, event("item/commandExecution/outputDelta", ["turnId": "t", "itemId": "c", "delta": "!"]))

        #expect(try command(try only(later)).truncated)
    }

    // MARK: 出错

    @Test("记下让回合结束的错误")
    func recordsAnErrorThatEndsTheTurn() throws {
        let turns = apply(
            [], turnStarted("t"),
            event("error", ["turnId": "t", "willRetry": false, "error": ["message": "连不上模型"]]))

        #expect(try only(turns).error == "连不上模型")
    }

    @Test("服务器还在重试的错误不用说")
    func saysNothingAboutAnErrorTheServerIsAlreadyRetrying() throws {
        let turns = apply(
            [], turnStarted("t"),
            event("error", ["turnId": "t", "willRetry": true, "error": ["message": "暂时的"]]))

        #expect(try only(turns).error == nil)
    }

    @Test("没带回合号的错误记在最后一个回合上")
    func putsAnErrorWithoutATurnOnTheLatestTurn() {
        let turns = apply(
            [], turnStarted("a"), turnCompleted("a"), turnStarted("b"),
            event("error", ["willRetry": false, "error": ["message": "出错了"]]))

        #expect(turns[0].error == nil)
        #expect(turns[1].error == "出错了")
    }

    @Test("没有回合可记、或没有说明文字的错误忽略")
    func anErrorWithNowhereToGoOrNothingToSayIsIgnored() {
        #expect(apply([], event("error", ["willRetry": false, "error": ["message": "孤儿"]])).isEmpty)
        let before = apply([], turnStarted("t"))
        #expect(apply(before, event("error", ["turnId": "t", "error": ["code": 1]])) == before)
        #expect(apply(before, event("error", ["turnId": "t", "error": "字符串不是对象"])) == before)
    }

    @Test("之后到的完成事件不抹掉已经记下的错误")
    func aLaterCompletionDoesNotWipeOutARecordedError() throws {
        let turns = apply(
            [], turnStarted("t"),
            event("error", ["turnId": "t", "willRetry": false, "error": ["message": "原因"]]),
            turnCompleted("t", status: "failed"))

        let turn = try only(turns)
        #expect(turn.status == .failed)
        #expect(turn.error == "原因")
    }

    // MARK: 没动的部分保持原样

    @Test("增量只改它落到的那一项，别的条目与回合原样不动")
    func onlyTheItemADeltaLandsOnChanges() throws {
        let before = apply(
            [], turnStarted("a"), turnCompleted("a"), turnStarted("t"), itemCompleted("t", userItem("u", "问")),
            itemStarted("t", agentItem("a", "")))

        let after = apply(before, agentDelta("t", "a", "答"))

        #expect(after[0] == before[0])
        #expect(after[1].items[0] == before[1].items[0])
        #expect(after[1].items[1] != before[1].items[1])
        #expect(after[1].items[1] == .agentMessage(id: "a", text: "答"))
    }

    @Test("计划的增量也一样边来边接")
    func planDeltasAccumulateToo() throws {
        let turns = apply(
            [], turnStarted("t"), event("item/plan/delta", ["turnId": "t", "itemId": "p", "delta": "1. 查看"]),
            event("item/plan/delta", ["turnId": "t", "itemId": "p", "delta": "\n2. 修改"]))

        #expect(try only(turns).items == [.plan(id: "p", text: "1. 查看\n2. 修改")])
    }
}
