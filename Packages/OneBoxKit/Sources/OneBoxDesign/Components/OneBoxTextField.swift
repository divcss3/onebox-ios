import SwiftUI

/// FieldLayout 是标签与输入框的排法。
public enum FieldLayout: Sendable, Equatable {
    /// stacked 是标签在上、输入框占满一行（默认）。
    case stacked
    /// inline 是标签在左、输入框在右取固定的宽 `boxWidth`：一两个字的短值（间隔小时数、份数）不必占满一行，
    /// 标签也不用挤在窄框上方折行。一行放不下（字号放大、标签很长）就退回 `stacked`；
    /// 提示与错误仍写在整行下面，不挤在窄框里折行。
    case inline(boxWidth: CGFloat)
}

/// FieldChrome 是所有文字控件共用的外壳，对应 Web 的 `AppleField` 的用途：标签、圆角的淡底框（聚焦与出错时才有边），
/// 以及下方的提示或错误（错误覆盖提示）。控件本身与框内右侧的后缀（比如发送按钮）由调用方放进来。
struct FieldChrome<Content: View, Suffix: View>: View {
    let label: String
    /// labelVisible 为假时不画标签（上方另有表头或行标题的网格里，每格再写一遍只是重复）；读屏仍读 `label`。
    let labelVisible: Bool
    let layout: FieldLayout
    let hint: String?
    let error: String?
    let identifier: String?
    let isFocused: Bool
    let content: Content
    let suffix: Suffix

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    init(
        label: String, labelVisible: Bool = true, layout: FieldLayout = .stacked, hint: String?, error: String?,
        identifier: String?, isFocused: Bool, @ViewBuilder content: () -> Content, @ViewBuilder suffix: () -> Suffix
    ) {
        self.label = label
        self.labelVisible = labelVisible
        self.layout = layout
        self.hint = hint
        self.error = error
        self.identifier = identifier
        self.isFocused = isFocused
        self.content = content()
        self.suffix = suffix()
    }

    private var isInvalid: Bool { error != nil }

    /// borderColor 是框的边：出错是 danger，聚焦是 accent；平时不画边，框靠淡淡的底色与背景分开（系统输入框的做法）。
    /// 系统开了「增强对比度」时才画一圈 ink-muted 的发丝边：Web 表单控件的边对比度够 3:1，iOS 在需要的人那里补上。
    private var borderColor: Color? {
        if isInvalid { return Token.danger }
        if isFocused { return Token.accent }
        return contrast == .increased ? Token.inkMuted : nil
    }

    var body: some View {
        if case .inline(let boxWidth) = layout, labelVisible {
            ViewThatFits(in: .horizontal) {
                inlineRow(boxWidth: boxWidth)
                stackedRow
            }
        } else {
            stackedRow
        }
    }

    private var stackedRow: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if labelVisible {
                labelText
            }
            box
            message
        }
    }

    private func inlineRow(boxWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                labelText
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                box
                    .frame(width: boxWidth)
            }
            message
        }
    }

    private var labelText: some View {
        Text(label)
            .font(Typography.rowDetail.weight(.medium))
            .foregroundStyle(.ink)
    }

    private var box: some View {
        HStack(spacing: 0) {
            content
            suffix.padding(.trailing, Spacing.md)
        }
        .frame(minHeight: Metrics.minTapTarget)
        .background(
            Token.shade.opacity(ShadeLevel.faint.opacity(in: colorScheme) * (isEnabled ? 1 : 0.6)),
            in: .rect(cornerRadius: Radius.control)
        )
        .overlay {
            if let borderColor {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(
                        borderColor, lineWidth: isInvalid || isFocused ? 1.5 : max(1 / displayScale, 1))
            }
        }
        .opacity(isEnabled ? 1 : 0.6)
    }

    @ViewBuilder private var message: some View {
        if let error {
            Text(error)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .accessibilityIdentifier(identifier.map { "\($0).error" } ?? "")
        } else if let hint {
            Text(hint)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier(identifier.map { "\($0).hint" } ?? "")
        }
    }
}

extension View {
    /// fieldBox 把一块不是文字输入的控件（下拉选择之类）画成输入框的样子：与 `OneBoxTextField` 同一种圆角淡底，
    /// 高度不小于 44 pt；系统开了「增强对比度」时同样补一圈发丝边。调用方自己管框里的左右边距。
    public func fieldBox() -> some View {
        modifier(FieldBox())
    }
}

private struct FieldBox: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .frame(minHeight: Metrics.minTapTarget)
            .background(
                Token.shade.opacity(ShadeLevel.faint.opacity(in: colorScheme) * (isEnabled ? 1 : 0.6)),
                in: .rect(cornerRadius: Radius.control)
            )
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(Token.inkMuted, lineWidth: max(1 / displayScale, 1))
                }
            }
    }
}

/// OneBoxTextField 是单行文字输入框，对应 Web 的 `AppleInput`：标签在上、`error` 覆盖 `hint`、框内右侧可放后缀。
/// 输入的值直接显示：口令、令牌、密钥、验证码也一样，不遮成圆点（根目录红线 13），所以这里没有安全输入的开关；
/// 要换键盘用 `keyboard`，要让系统帮着填验证码用 `contentType: .oneTimeCode`。
public struct OneBoxTextField<Suffix: View>: View {
    private let label: String
    private let prefix: String?
    @Binding private var text: String
    private let placeholder: String
    private let hint: String?
    private let error: String?
    private let keyboard: UIKeyboardType
    private let contentType: UITextContentType?
    private let autocapitalization: TextInputAutocapitalization
    private let submitLabel: SubmitLabel
    private let maxLength: Int?
    private let mono: Bool
    private let showsLabel: Bool
    private let layout: FieldLayout
    private let identifier: String?
    private let externalFocus: Binding<Bool>?
    private let onSubmit: (() -> Void)?
    private let suffix: Suffix

    /// draft 是输入框里实际显示的文字。调用方的绑定可能改写用户输入的内容（只留数字、截断），
    /// 绑定值没变时 SwiftUI 不会把它推回输入框，显示的就和调用方手里的对不上；所以输入框自己存一份，输入停下之后读回绑定留下的值再写回来。
    @State private var draft: String
    /// settleTask 是「等输入停下，再把 `draft` 改回绑定留下的值」的待办；又有新输入就取消重来。
    @State private var settleTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    /// init 的 `identifier` 是界面测试用的无障碍标识：输入框本身用它，错误与提示是它加 `.error`、`.hint`。
    /// `focus` 让调用方也能决定焦点（出错了把光标送回这个框、发出验证码后送去验证码框），对应 Web `AppleInput` 暴露的 `focus()`；
    /// 用户点进、点出这个框时它也跟着变。`showsLabel` 传 false 只是不画标签（读屏仍读它），对应 Web 的 `sr-only` 标签。
    /// `layout` 默认标签在上；传 `.inline(boxWidth:)` 让短值的框靠右、标签在它左边同一行。
    public init(
        _ label: String, text: Binding<String>, prefix: String? = nil, placeholder: String = "", hint: String? = nil,
        error: String? = nil, keyboard: UIKeyboardType = .default, contentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .never, submitLabel: SubmitLabel = .done,
        maxLength: Int? = nil, mono: Bool = false, showsLabel: Bool = true, layout: FieldLayout = .stacked,
        identifier: String? = nil, focus: Binding<Bool>? = nil, onSubmit: (() -> Void)? = nil,
        @ViewBuilder suffix: () -> Suffix
    ) {
        self.label = label
        self.prefix = prefix
        _text = text
        _draft = State(initialValue: text.wrappedValue)
        self.placeholder = placeholder
        self.hint = hint
        self.error = error
        self.keyboard = keyboard
        self.contentType = contentType
        self.autocapitalization = autocapitalization
        self.submitLabel = submitLabel
        self.maxLength = maxLength
        self.mono = mono
        self.showsLabel = showsLabel
        self.layout = layout
        self.identifier = identifier
        externalFocus = focus
        self.onSubmit = onSubmit
        self.suffix = suffix()
    }

    public var body: some View {
        FieldChrome(
            label: label, labelVisible: showsLabel, layout: layout, hint: hint, error: error, identifier: identifier,
            isFocused: isFocused
        ) {
            HStack(spacing: 0) {
                if let prefix {
                    Text(verbatim: prefix)
                        .font(Typography.rowTitle)
                        .foregroundStyle(.ink)
                        .padding(.leading, Spacing.md)
                        .accessibilityHidden(true)
                }
                TextField(placeholder, text: $draft)
                    .font(mono ? Typography.rowTitle.monospaced() : Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .keyboardType(keyboard)
                    .textContentType(contentType)
                    .textInputAutocapitalization(autocapitalization)
                    .autocorrectionDisabled()
                    .submitLabel(submitLabel)
                    .onSubmit { onSubmit?() }
                    .focused($isFocused)
                    .padding(.leading, prefix == nil ? Spacing.md : Spacing.sm)
                    .padding(.trailing, Spacing.md)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                    .accessibilityLabel(label)
                    .accessibilityHint(error ?? hint ?? "")
                    .accessibilityIdentifier(identifier ?? "")
            }
        } suffix: {
            suffix
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onChange(of: draft) { _, typed in commit(typed) }
        .onChange(of: text) { settle() }
        .onDisappear { settleTask?.cancel() }
        .onChange(of: isFocused) { _, focused in
            if externalFocus?.wrappedValue != focused { externalFocus?.wrappedValue = focused }
        }
        .onChange(of: externalFocus?.wrappedValue) { _, wanted in
            if let wanted, wanted != isFocused { isFocused = wanted }
        }
    }
}

extension OneBoxTextField {
    /// commit 把用户刚输入的文字（超过 `maxLength` 的截掉）交给调用方的绑定，再安排把绑定留下的值写回输入框（见 `settle`）。
    private func commit(_ typed: String) {
        var value = typed
        if let maxLength, value.count > maxLength { value = String(value.prefix(maxLength)) }
        if text != value { text = value }
        settle()
    }

    /// settle 在输入框显示的文字与绑定留下的值不一致时，等 `settleDelay` 内没有新输入，再把显示改回绑定的值。
    /// 不能边输入边改：按键一连串地进来时，中途改写输入框，SwiftUI 就收不到随后的几个按键，
    /// 输入框里会多出几位而绑定里没有（界面测试每 16 毫秒打一个字，改写紧跟着按键时约三成会这样）。
    private func settle() {
        settleTask?.cancel()
        guard draft != text else {
            settleTask = nil
            return
        }
        settleTask = Task { @MainActor in
            try? await Task.sleep(for: settleDelay)
            guard !Task.isCancelled, draft != text else { return }
            draft = text
        }
    }
}

/// settleDelay 是多久没有新输入就算「停下」：比连续按键的间隔（界面测试 16 毫秒，快手约 60 毫秒）长，改写不会插在一串按键中间；
/// 又短到用户几乎看不出多出来的字符停留过。
private let settleDelay: Duration = .milliseconds(80)

extension OneBoxTextField where Suffix == EmptyView {
    public init(
        _ label: String, text: Binding<String>, prefix: String? = nil, placeholder: String = "", hint: String? = nil,
        error: String? = nil, keyboard: UIKeyboardType = .default, contentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .never, submitLabel: SubmitLabel = .done,
        maxLength: Int? = nil, mono: Bool = false, showsLabel: Bool = true, layout: FieldLayout = .stacked,
        identifier: String? = nil, focus: Binding<Bool>? = nil, onSubmit: (() -> Void)? = nil
    ) {
        self.init(
            label, text: text, prefix: prefix, placeholder: placeholder, hint: hint, error: error, keyboard: keyboard,
            contentType: contentType, autocapitalization: autocapitalization, submitLabel: submitLabel,
            maxLength: maxLength, mono: mono, showsLabel: showsLabel, layout: layout, identifier: identifier,
            focus: focus, onSubmit: onSubmit
        ) { EmptyView() }
    }
}

/// OneBoxTextArea 是多行文字输入框，对应 Web 的 `AppleTextarea`：同样的外壳，`rows` 是至少几行，`mono` 用等宽字体放代码与数据，
/// 框内右侧可放后缀（比如一个「常用」按钮）。`singleLine` 用于本是一行文字、排成几行只为读得完整的内容（比如地址）：
/// 换行键不换行，粘贴进来的换行变成空格；`maxLength` 超出的部分截掉。
public struct OneBoxTextArea<Suffix: View>: View {
    private let label: String
    @Binding private var text: String
    private let placeholder: String
    private let hint: String?
    private let error: String?
    private let rows: Int
    private let mono: Bool
    private let maxLength: Int?
    private let singleLine: Bool
    private let identifier: String?
    private let suffix: Suffix

    /// draft 与 settleTask 的用意同 `OneBoxTextField`：绑定可能改写输入的内容（压平换行、截断），显示的要靠它写回去。
    @State private var draft: String
    @State private var settleTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    public init(
        _ label: String, text: Binding<String>, placeholder: String = "", hint: String? = nil, error: String? = nil,
        rows: Int = 4, mono: Bool = false, maxLength: Int? = nil, singleLine: Bool = false, identifier: String? = nil,
        @ViewBuilder suffix: () -> Suffix
    ) {
        self.label = label
        _text = text
        _draft = State(initialValue: text.wrappedValue)
        self.placeholder = placeholder
        self.hint = hint
        self.error = error
        self.rows = rows
        self.mono = mono
        self.maxLength = maxLength
        self.singleLine = singleLine
        self.identifier = identifier
        self.suffix = suffix()
    }

    public var body: some View {
        FieldChrome(label: label, hint: hint, error: error, identifier: identifier, isFocused: isFocused) {
            TextField(placeholder, text: $draft, axis: .vertical)
                .font(mono ? Typography.rowTitle.monospaced() : Typography.rowTitle)
                .foregroundStyle(.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .lineLimit(rows...)
                .focused($isFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .accessibilityLabel(label)
                .accessibilityHint(error ?? hint ?? "")
                .accessibilityIdentifier(identifier ?? "")
        } suffix: {
            suffix
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onChange(of: draft) { _, typed in commit(typed) }
        .onChange(of: text) { settle() }
        .onDisappear { settleTask?.cancel() }
    }

    /// commit 把用户刚输入的文字整理之后交给绑定：单行的压平换行，超过 `maxLength` 的截掉。
    private func commit(_ typed: String) {
        var value = typed
        if singleLine { value = Self.flatten(value) }
        if let maxLength, value.count > maxLength { value = String(value.prefix(maxLength)) }
        if text != value { text = value }
        settle()
    }

    /// settle 的做法同 `OneBoxTextField`：输入停下来之后，把显示的文字改回绑定留下的值。
    private func settle() {
        settleTask?.cancel()
        guard draft != text else {
            settleTask = nil
            return
        }
        settleTask = Task { @MainActor in
            try? await Task.sleep(for: settleDelay)
            guard !Task.isCancelled, draft != text else { return }
            draft = text
        }
    }

    /// flatten 把连续的几处换行（含 `\r\n`）算一处、换成一个空格，和服务端的折法、Web 的 `flatten` 一致。
    /// 按 Unicode 标量逐个看：`\r\n` 在 Swift 里是一个字符，按字符匹配会漏掉它。
    static func flatten(_ text: String) -> String {
        var flat = String.UnicodeScalarView()
        var inBreak = false
        for scalar in text.unicodeScalars {
            if scalar == "\n" || scalar == "\r" {
                if !inBreak { flat.append(" ") }
                inBreak = true
            } else {
                flat.append(scalar)
                inBreak = false
            }
        }
        return String(flat)
    }
}

extension OneBoxTextArea where Suffix == EmptyView {
    public init(
        _ label: String, text: Binding<String>, placeholder: String = "", hint: String? = nil, error: String? = nil,
        rows: Int = 4, mono: Bool = false, maxLength: Int? = nil, singleLine: Bool = false, identifier: String? = nil
    ) {
        self.init(
            label, text: text, placeholder: placeholder, hint: hint, error: error, rows: rows, mono: mono,
            maxLength: maxLength, singleLine: singleLine, identifier: identifier
        ) { EmptyView() }
    }
}
