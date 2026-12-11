import OneBoxDesign
import SwiftUI

/// AgentStepCard 是对话里一条可以折叠的步骤（思考、命令、文件修改），对应 Web 的 `AppleCollapse`：
/// 不透明的 `surface` 底加一根发丝边，圆角比卡片小一档；一行标题，右边是一小段状态文字，点一下展开。
/// 收起时内容不进视图树：命令输出可以很长，一屏几十个折叠块不该都画出来。
struct AgentStepCard<Content: View>: View {
    let identifier: String
    let title: String
    /// meta 是标题右侧的状态文字（「运行中」「退出码 1」）；空就不显示。
    let meta: String
    private let content: Content

    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize

    init(identifier: String, title: String, meta: String = "", @ViewBuilder content: () -> Content) {
        self.identifier = identifier
        self.title = title
        self.meta = meta
        self.content = content()
    }

    var body: some View {
        DisclosureSection(identifier: identifier) { _ in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // 放大字号后一行放不下标题，宁可多占几行，也不要被截成看不出在做什么。
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.ink)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 1)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.footnote)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("\(identifier).meta")
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 8) { content }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 12)
        .background(.surface, in: .rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1 / displayScale)
        }
        .accessibilityElement(children: .contain)
    }
}

/// AgentTextBox 是命令、命令输出与文件差异的等宽文字框，对应 Web 的 `PRE`：太长时限高，在里面滚。
/// 框里的字可以长按复制整段；它自己会滚动，所以要有名字（`label`），读屏软件才知道这一块是什么。
struct AgentTextBox: View {
    /// maxHeight 是框最高多少点：与 Web 的 `max-h-72`（18rem）一致。
    static let maxHeight: CGFloat = 288

    let content: AttributedString
    /// copyText 是长按「复制」时进剪贴板的内容；差异上了色，复制出来的仍是纯文本。
    let copyText: String
    let label: String
    let identifier: String

    var body: some View {
        ScrollView(.vertical) {
            Text(content)
                .font(.footnote.monospaced())
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(maxHeight: Self.maxHeight)
        .background(Token.shade.opacity(0.04), in: .rect(cornerRadius: Radius.control))
        .agentCopyMenu(copyText)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    init(_ text: String, label: String, identifier: String) {
        self.init(content: AttributedString(text), copyText: text, label: label, identifier: identifier)
    }

    init(content: AttributedString, copyText: String, label: String, identifier: String) {
        self.content = content
        self.copyText = copyText
        self.label = label
        self.identifier = identifier
    }
}

/// AgentCopyMenu 给一块内容加上长按菜单里的「复制」。
struct AgentCopyMenu: ViewModifier {
    let text: String

    @Environment(\.toolContext) private var context

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(AgentMessages.copy, systemImage: "doc.on.doc") {
                guard let toasts = context?.toasts else { return }
                AgentClipboard.copy(text, toasts: toasts)
            }
        }
    }
}

extension View {
    func agentCopyMenu(_ text: String) -> some View {
        modifier(AgentCopyMenu(text: text))
    }
}
