import OneBoxDesign
import SwiftUI

/// AgentItemView 画对话里的一个条目，对应 Web 的 `ItemView.vue`：用户的话靠右、回答是 Markdown、思考与命令与文件修改各是一张折叠的卡片、
/// 工具调用与搜索是一行小字、计划是一块带标题的框、提示居中。
/// 条目是值类型，没变的条目不重画（`Equatable`）：回复一个字一个字地长，只有最后一条在变。
struct AgentItemView: View, Equatable {
    let item: AgentItem
    /// live 是这一条还在生成（所在回合在跑、它又是最后一条）：思考据此显示「思考中…」。
    let live: Bool

    var body: some View {
        switch item {
        case .userMessage(let id, let text):
            AgentUserMessage(id: id, text: text)
        case .agentMessage(let id, let text):
            // 标识要落在一个容器上：不加 `contain`，SwiftUI 会把它分给 Markdown 里的每个段落与表格单元格。
            MarkdownView(source: text)
                .agentCopyMenu(text)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("agent.item.\(id)")
        case .reasoning(let reasoning):
            AgentReasoningCard(reasoning: reasoning, live: live)
        case .command(let command):
            AgentCommandCard(command: command)
        case .fileChange(let change):
            AgentFileChangeCard(change: change)
        case .toolCall(let call):
            AgentToolCallRow(call: call)
        case .webSearch(let id, let query):
            AgentNoteRow(systemImage: "magnifyingglass", text: AttributedString(AgentMessages.search(query)))
                .accessibilityIdentifier("agent.item.\(id)")
        case .plan(let id, let text):
            AgentPlanBox(id: id, text: text)
        case .notice(let id, let text):
            Text(text)
                .font(Typography.rowTitle)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("agent.item.\(id)")
        }
    }
}

/// AgentUserMessage 是用户的一句话：靠右的一块淡底，最宽不占满整行，免得和回答混在一起。
private struct AgentUserMessage: View {
    let id: String
    let text: String

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 40)
            Text(text)
                .font(Typography.rowTitle)
                .foregroundStyle(.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Token.shade.opacity(0.06), in: .rect(cornerRadius: Radius.card))
                .agentCopyMenu(text)
                .accessibilityIdentifier("agent.item.\(id)")
        }
    }
}

private struct AgentReasoningCard: View {
    let reasoning: AgentReasoning
    let live: Bool

    var body: some View {
        // 模型什么都没写（思考内容不外传）就没有可折叠的东西。
        let text = AgentItemFormat.reasoningText(reasoning)
        if !text.isEmpty {
            AgentStepCard(
                identifier: "agent.item.\(reasoning.id)", title: AgentMessages.reasoningTitle,
                meta: live ? AgentMessages.thinking : ""
            ) {
                MarkdownView(source: text)
            }
        }
    }
}

private struct AgentCommandCard: View {
    let command: AgentCommand

    var body: some View {
        AgentStepCard(
            identifier: "agent.item.\(command.id)", title: AgentItemFormat.commandTitle(command.command),
            meta: AgentItemFormat.commandMeta(command)
        ) {
            if !command.cwd.isEmpty {
                Text(Self.monospaced(AgentMessages.commandIn(command.cwd), command.cwd))
                    .foregroundStyle(.inkSoft)
            }
            AgentTextBox(
                command.command, label: AgentMessages.commandRegion, identifier: "agent.item.\(command.id).command")
            Text(AgentMessages.output + (command.truncated ? AgentMessages.outputCut : ""))
                .foregroundStyle(.inkSoft)
                .padding(.top, 4)
            if command.output.isEmpty {
                Text(command.status == .inProgress ? AgentMessages.noOutputYet : AgentMessages.noOutput)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("agent.item.\(command.id).noOutput")
            } else {
                AgentTextBox(
                    command.output, label: AgentMessages.outputRegion, identifier: "agent.item.\(command.id).output")
            }
        }
    }

    /// monospaced 把整句话里的 `part`（目录、工具名这类要原样看清的东西）换成等宽字体。
    static func monospaced(_ text: String, _ part: String) -> AttributedString {
        var result = AttributedString(text)
        if let range = result.range(of: part, options: .backwards) {
            result[range].font = .footnote.monospaced()
        }
        return result
    }
}

private struct AgentFileChangeCard: View {
    let change: AgentFileChange

    var body: some View {
        AgentStepCard(
            identifier: "agent.item.\(change.id)", title: AgentItemFormat.fileChangeTitle(change),
            meta: AgentItemFormat.stepMeta(change.status)
        ) {
            if change.changes.isEmpty {
                Text(AgentMessages.noFilesYet).foregroundStyle(.inkSoft)
            } else {
                ForEach(Array(change.changes.enumerated()), id: \.offset) { index, edit in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Self.header(edit))
                            .foregroundStyle(.ink)
                        if !edit.diff.isEmpty {
                            AgentTextBox(
                                content: AgentDiffText.attributed(edit), copyText: edit.diff,
                                label: AgentMessages.diffOf(AgentItemFormat.fileName(edit.path)),
                                identifier: "agent.item.\(change.id).diff.\(index)")
                        }
                    }
                }
            }
        }
    }

    /// header 是一处改动的标题：动词加粗，后面是路径（挪了位置就写到哪里），路径等宽。
    private static func header(_ edit: AgentFileEdit) -> AttributedString {
        var verb = AttributedString(AgentItemFormat.changeVerb(edit))
        verb.font = .subheadline.weight(.medium)
        var path = AttributedString(" " + edit.path + (edit.movePath.map { " → \($0)" } ?? ""))
        path.font = .footnote.monospaced()
        verb.append(path)
        return verb
    }
}

private struct AgentToolCallRow: View {
    let call: AgentToolCall

    var body: some View {
        let meta = AgentItemFormat.stepMeta(call.status)
        VStack(alignment: .leading, spacing: 2) {
            AgentNoteRow(
                systemImage: "wrench",
                text: AgentCommandCard.monospaced(
                    AgentMessages.toolCall(call.name) + (meta.isEmpty ? "" : " · \(meta)"), call.name))
            if let error = call.error {
                Text(error)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.danger)
                    .padding(.leading, 24)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.item.\(call.id)")
    }
}

/// AgentNoteRow 是带一个小图标的一行小字：工具调用与搜索。
private struct AgentNoteRow: View {
    let systemImage: String
    let text: AttributedString

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage)
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(Typography.rowTitle)
                .foregroundStyle(.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AgentPlanBox: View {
    let id: String
    let text: String
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(AgentMessages.plan)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            MarkdownView(source: text)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1 / displayScale)
        }
        .agentCopyMenu(text)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.item.\(id)")
    }
}

/// AgentDiffText 把差异分好的行画成带颜色的文字：加上的绿、删掉的红、位置与文件头灰。
/// 每行开头的 `+`、`-` 仍然在，颜色只是加强，不是唯一的信号。
enum AgentDiffText {
    static func attributed(_ edit: AgentFileEdit) -> AttributedString {
        var result = AttributedString()
        let lines = AgentDiff.lines(of: edit)
        for (index, line) in lines.enumerated() {
            var text = AttributedString(line.text + (index < lines.count - 1 ? "\n" : ""))
            switch line.kind {
            case .added: text.foregroundColor = Token.success
            case .removed: text.foregroundColor = Token.danger
            case .hunk, .header: text.foregroundColor = Token.inkSoft
            case .context: break
            }
            result.append(text)
        }
        return result
    }
}
