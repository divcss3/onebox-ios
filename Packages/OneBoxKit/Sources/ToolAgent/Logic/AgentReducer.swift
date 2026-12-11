import Foundation
import OneBoxCore

/// AgentReducer 把 Codex 的回合、条目与事件整理成界面用的 `AgentTurn`，逐条对应 Web 的 `reducer.ts`。
///
/// Codex 的数据是驼峰命名的动态结构，服务器原样转发，字段不全可信：缺字段、类型不对、没见过的种类都有兜底，不抛错。
/// 全是纯函数，不改传进来的东西；回合与条目是值类型，没动的部分相等，界面据此只重画变化的部分。
enum AgentReducer {
    /// maxOutputChars 是一条命令的输出在页面里最多留多少字符（留末尾：报错和结论通常在最后），免得一个回合撑爆内存。
    /// 口径是 UTF-16 码元，与 Web 的 `string.length` 一致，两端同一段输出截在同一处。
    static let maxOutputChars = 256 * 1024

    /// maxPartIndex 是推理分段的下标上限：下标来自服务器，不能让它凭一个大数让我们分配一个巨大的数组。
    static let maxPartIndex = 64

    // MARK: 取值

    private typealias Fields = [String: JSONValue]

    private static func fields(_ value: JSONValue?) -> Fields {
        value?.objectValue ?? [:]
    }

    private static func text(_ value: JSONValue?) -> String? {
        value?.stringValue
    }

    private static func number(_ value: JSONValue?) -> Double? {
        guard let number = value?.numberValue, number.isFinite else { return nil }
        return number
    }

    private static func strings(_ value: JSONValue?) -> [String] {
        value?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    private static func errorMessage(_ value: JSONValue?) -> String? {
        text(fields(value)["message"])
    }

    // 不认识的状态当「已结束」：当成「进行中」的话，输入框会永远锁着。
    private static func turnStatus(_ value: JSONValue?) -> AgentTurnStatus {
        text(value).flatMap(AgentTurnStatus.init(rawValue:)) ?? .completed
    }

    /// 步骤的状态里没有 `interrupted`：那是整理时补的，不是 Codex 会报的；服务器真送来这个词也当已结束。
    private static func stepStatus(_ value: JSONValue?) -> AgentStepStatus {
        guard let status = text(value).flatMap(AgentStepStatus.init(rawValue:)), status != .interrupted else {
            return .completed
        }
        return status
    }

    /// tail 只留输出的末尾；起点落在一对代理字符中间时再丢一个，免得开头是半个字符。
    static func tail(_ output: String) -> (output: String, cut: Bool) {
        // UTF-8 的字节数取起来不费事，又不会比 UTF-16 的长度小：短的输出不用再数 UTF-16。
        guard output.utf8.count > maxOutputChars else { return (output, false) }
        let units = Array(output.utf16)
        guard units.count > maxOutputChars else { return (output, false) }
        var kept = units.suffix(maxOutputChars)
        if let first = kept.first, (0xDC00...0xDFFF).contains(first) { kept = kept.dropFirst() }
        return (String(decoding: kept, as: UTF16.self), true)
    }

    private static func userText(_ content: JSONValue?) -> String {
        guard let parts = content?.arrayValue else { return "" }
        return parts.map { part in
            let input = fields(part)
            return input["type"]?.stringValue == "text" ? (text(input["text"]) ?? "") : AgentMessages.attachment
        }.joined(separator: "\n")
    }

    private static func fileEdits(_ value: JSONValue?) -> [AgentFileEdit] {
        guard let entries = value?.arrayValue else { return [] }
        return entries.map { entry in
            let change = fields(entry)
            let kind = fields(change["kind"])
            let type = text(kind["type"])
            return AgentFileEdit(
                path: text(change["path"]) ?? "",
                kind: type == "add" ? .add : type == "delete" ? .delete : .update,
                movePath: text(kind["move_path"]),
                diff: text(change["diff"]) ?? "")
        }
    }

    // MARK: 条目与回合

    /// normalizeItem 把 Codex 的一个条目整理成界面用的形状。没有 `id` 或 `type` 的认不出是什么，也没法在界面里标识，返回 nil。
    static func normalizeItem(_ raw: JSONValue) -> AgentItem? {
        let item = fields(raw)
        guard let id = text(item["id"]), let type = text(item["type"]) else { return nil }
        switch type {
        case "userMessage":
            return .userMessage(id: id, text: userText(item["content"]))
        case "agentMessage":
            return .agentMessage(id: id, text: text(item["text"]) ?? "")
        case "reasoning":
            return .reasoning(
                AgentReasoning(id: id, summary: strings(item["summary"]), content: strings(item["content"])))
        case "plan":
            return .plan(id: id, text: text(item["text"]) ?? "")
        case "commandExecution":
            let (output, cut) = tail(text(item["aggregatedOutput"]) ?? "")
            return .command(
                AgentCommand(
                    id: id, command: text(item["command"]) ?? "", cwd: text(item["cwd"]) ?? "",
                    status: stepStatus(item["status"]), output: output,
                    truncated: cut || item["outputTruncated"]?.boolValue == true, exitCode: number(item["exitCode"]),
                    durationMs: number(item["durationMs"])))
        case "fileChange":
            return .fileChange(
                AgentFileChange(id: id, status: stepStatus(item["status"]), changes: fileEdits(item["changes"])))
        case "mcpToolCall":
            return .toolCall(
                AgentToolCall(
                    id: id, name: "\(text(item["server"]) ?? "")/\(text(item["tool"]) ?? "")",
                    status: stepStatus(item["status"]), error: errorMessage(item["error"])))
        case "dynamicToolCall", "collabAgentToolCall":
            return .toolCall(
                AgentToolCall(id: id, name: text(item["tool"]) ?? "", status: stepStatus(item["status"]), error: nil))
        case "webSearch":
            return .webSearch(id: id, query: text(item["query"]) ?? "")
        case "contextCompaction":
            return .notice(id: id, text: AgentMessages.contextCompacted)
        default:
            return .notice(id: id, text: AgentMessages.unknownItem(type))
        }
    }

    /// normalizeTurn 把 Codex 持久化的一个回合整理成界面用的形状；没有 `id` 的返回 nil。
    static func normalizeTurn(_ raw: JSONValue) -> AgentTurn? {
        let turn = fields(raw)
        guard let id = text(turn["id"]) else { return nil }
        return AgentTurn(
            id: id, status: turnStatus(turn["status"]),
            items: turn["items"]?.arrayValue?.compactMap(normalizeItem) ?? [],
            error: errorMessage(turn["error"]), durationMs: number(turn["durationMs"]))
    }

    private static func freshTurn(_ id: String) -> AgentTurn {
        AgentTurn(id: id, status: .inProgress)
    }

    /// patchTurn 改其中一个回合（活的永远在最后，所以从后往前找）。没有就先建一个占位：事件缓冲不完整时，事件可能先于回合的开始到。
    private static func patchTurn(_ turns: [AgentTurn], _ id: String, _ edit: (AgentTurn) -> AgentTurn) -> [AgentTurn] {
        guard let index = turns.lastIndex(where: { $0.id == id }) else {
            return turns + [edit(freshTurn(id))]
        }
        var out = turns
        out[index] = edit(turns[index])
        return out
    }

    private static func upsert(_ items: [AgentItem], _ item: AgentItem) -> [AgentItem] {
        var out = items
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            out[index] = item
        } else {
            out.append(item)
        }
        return out
    }

    /// settle 处理回合已经结束、里面却还有「进行中」的步骤：中断时 Codex 只发回合的结束，不会补发这些步骤的，
    /// 不标出来它们会一直显示「运行中」。
    private static func settle(_ item: AgentItem) -> AgentItem {
        switch item {
        case .command(var step) where step.status == .inProgress:
            step.status = .interrupted
            return .command(step)
        case .fileChange(var step) where step.status == .inProgress:
            step.status = .interrupted
            return .fileChange(step)
        case .toolCall(var step) where step.status == .inProgress:
            step.status = .interrupted
            return .toolCall(step)
        default:
            return item
        }
    }

    /// patchItem 对条目追加增量。条目没见过开头时凭增量先建起来（事件缓冲不完整时会这样），
    /// 已有但种类不对的不动：`edit` 遇到不是自己的种类要原样交回，增量不能落到别的条目上。
    private static func patchItem(
        _ turns: [AgentTurn], _ params: Fields, fresh: (String) -> AgentItem, edit: (AgentItem) -> AgentItem
    ) -> [AgentTurn] {
        guard let turnID = text(params["turnId"]), let itemID = text(params["itemId"]) else { return turns }
        return patchTurn(turns, turnID) { turn in
            var next = turn
            if let index = turn.items.firstIndex(where: { $0.id == itemID }) {
                next.items[index] = edit(turn.items[index])
            } else {
                next.items.append(edit(fresh(itemID)))
            }
            return next
        }
    }

    private static func partIndex(_ value: JSONValue?) -> Int? {
        guard let index = value?.intValue, index >= 0, index < maxPartIndex else { return nil }
        return index
    }

    private static func setPart(_ parts: [String], _ index: Int, _ update: (String) -> String) -> [String] {
        var next = parts
        while next.count <= index { next.append("") }
        next[index] = update(next[index])
        return next
    }

    private enum ReasoningField {
        case summary
        case content
    }

    private static func reasoningDelta(
        _ turns: [AgentTurn], _ params: Fields, field: ReasoningField, index: JSONValue?, delta: String
    ) -> [AgentTurn] {
        guard let at = partIndex(index) else { return turns }
        return patchItem(
            turns, params, fresh: { .reasoning(AgentReasoning(id: $0)) },
            edit: { item in
                guard case .reasoning(var reasoning) = item else { return item }
                switch field {
                case .summary: reasoning.summary = setPart(reasoning.summary, at) { $0 + delta }
                case .content: reasoning.content = setPart(reasoning.content, at) { $0 + delta }
                }
                return .reasoning(reasoning)
            })
    }

    private static func appendOutput(_ command: AgentCommand, _ delta: String) -> AgentCommand {
        let (output, cut) = tail(command.output + delta)
        var next = command
        next.output = output
        next.truncated = command.truncated || cut
        return next
    }

    private static func apply(_ turns: [AgentTurn], _ event: AgentStreamEvent) -> [AgentTurn] {
        let params = fields(event.params)
        let delta = text(params["delta"]) ?? ""

        switch event.method {
        case "turn/started":
            guard let id = text(fields(params["turn"])["id"]) else { return turns }
            // 同一个 id 重新开始就整个换掉：发送时先放进去的临时回合，和服务器后来报的是同一个。
            guard let index = turns.lastIndex(where: { $0.id == id }) else { return turns + [freshTurn(id)] }
            var out = turns
            out[index] = freshTurn(id)
            return out

        case "turn/completed":
            let raw = fields(params["turn"])
            guard let id = text(raw["id"]) else { return turns }
            return patchTurn(turns, id) { turn in
                var next = turn
                next.status = turnStatus(raw["status"])
                next.error = errorMessage(raw["error"]) ?? turn.error
                next.durationMs = number(raw["durationMs"]) ?? turn.durationMs
                // 完成事件通常不带条目；缓冲里什么都没有时才用它带的。
                var items = turn.items
                if items.isEmpty, let carried = raw["items"]?.arrayValue { items = carried.compactMap(normalizeItem) }
                next.items = items.map(settle)
                return next
            }

        case "item/started", "item/completed":
            guard let turnID = text(params["turnId"]), let item = normalizeItem(params["item"] ?? .null) else {
                return turns
            }
            return patchTurn(turns, turnID) { turn in
                var next = turn
                next.items = upsert(turn.items, item)
                return next
            }

        case "item/agentMessage/delta":
            return patchItem(
                turns, params, fresh: { .agentMessage(id: $0, text: "") },
                edit: { item in
                    guard case .agentMessage(let id, let text) = item else { return item }
                    return .agentMessage(id: id, text: text + delta)
                })

        case "item/plan/delta":
            return patchItem(
                turns, params, fresh: { .plan(id: $0, text: "") },
                edit: { item in
                    guard case .plan(let id, let text) = item else { return item }
                    return .plan(id: id, text: text + delta)
                })

        case "item/commandExecution/outputDelta":
            return patchItem(
                turns, params, fresh: { .command(AgentCommand(id: $0)) },
                edit: { item in
                    guard case .command(let command) = item else { return item }
                    return .command(appendOutput(command, delta))
                })

        case "item/reasoning/summaryTextDelta":
            return reasoningDelta(turns, params, field: .summary, index: params["summaryIndex"], delta: delta)
        case "item/reasoning/summaryPartAdded":
            return reasoningDelta(turns, params, field: .summary, index: params["summaryIndex"], delta: "")
        case "item/reasoning/textDelta":
            return reasoningDelta(turns, params, field: .content, index: params["contentIndex"], delta: delta)

        case "error":
            // 服务器还在重试的错误不用告诉用户，成了才算数。
            if params["willRetry"]?.boolValue == true { return turns }
            guard let message = errorMessage(params["error"]), let id = text(params["turnId"]) ?? turns.last?.id else {
                return turns
            }
            return patchTurn(turns, id) { turn in
                var next = turn
                next.error = message
                return next
            }

        default:
            return turns
        }
    }

    // MARK: 对外

    /// applyEvents 把一批事件按顺序用到回合列表上，返回新列表。不修改传进来的东西。
    static func applyEvents(_ turns: [AgentTurn], _ events: [AgentStreamEvent]) -> [AgentTurn] {
        var out = turns
        for event in events { out = apply(out, event) }
        return out
    }

    /// settleStale 处理服务器说没有回合在跑、列表里却还有「进行中」的：它是中途断了（崩溃、重启）留下的，
    /// 标成「已中断」，别让输入框一直锁着。
    static func settleStale(_ turns: [AgentTurn], running: Bool) -> [AgentTurn] {
        guard !running, turns.contains(where: { $0.status == .inProgress }) else { return turns }
        return turns.map { turn in
            guard turn.status == .inProgress else { return turn }
            var next = turn
            next.status = .interrupted
            next.items = turn.items.map(settle)
            return next
        }
    }

    /// foldSnapshot 把打开会话时的快照合成回合列表：已持久化的回合，加上服务器缓冲里正在进行的那个回合的事件。
    static func foldSnapshot(_ snapshot: AgentSnapshot) -> [AgentTurn] {
        var turns = snapshot.turns.compactMap(normalizeTurn)
        if let live = snapshot.live {
            // 事件是从回合开头起的：以它为准，重新搭一遍；磁盘上那份可能只存了一半。
            if !live.partial { turns = turns.filter { $0.id != live.turnID } }
            turns = applyEvents(turns, live.events)
        }
        return settleStale(turns, running: snapshot.running)
    }
}
