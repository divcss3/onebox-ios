import OneBoxCore

/// ShellTab 是标签栏里的一项：一个应用，或者最后一项「更多」。
public enum ShellTab: Hashable, Sendable {
    case tool(String)
    case more
}

/// MoreRoute 是「更多」里推入的页面：点开其中一个应用。
public struct MoreRoute: Hashable, Sendable {
    public let toolID: String

    public init(toolID: String) {
        self.toolID = toolID
    }
}

/// ShellLayout 是标签栏的编排：哪几个应用优先放进标签栏、各用哪个系统符号。
/// 它是 App 的一份约定（`OneBox/ShellLayout.swift` 里写），外壳只照着排；注册表里的应用改了、没改它，也不会出空标签。
public struct ShellLayout: Sendable, Equatable {
    /// moreTitle 是最后一项的名字。
    public static let moreTitle = "更多"
    /// moreSymbol 是「更多」标签的符号。
    public static let moreSymbol = "ellipsis"
    /// fallbackSymbol 是没登记符号的应用用的：九宫格。
    public static let fallbackSymbol = "square.grid.2x2"

    /// preferredTabIDs 是优先放进标签栏的应用，按这个顺序；用不了的跳过。
    public let preferredTabIDs: [String]
    /// symbols 是应用 id 到系统符号名的对照；标签栏与「更多」里的应用行都用它。
    public let symbols: [String: String]
    /// tabCount 是标签栏里应用的个数（不含「更多」）：系统的标签栏放五个是上限，留一个给「更多」，再留余量给大字号。
    public let tabCount: Int

    public init(preferredTabIDs: [String], symbols: [String: String], tabCount: Int = 3) {
        self.preferredTabIDs = preferredTabIDs
        self.symbols = symbols
        self.tabCount = tabCount
    }

    public func symbol(for toolID: String) -> String {
        symbols[toolID] ?? Self.fallbackSymbol
    }

    /// tabTools 从他用得了的应用里挑出标签栏里的那几个：先按 `preferredTabIDs` 的顺序，不够 `tabCount` 个就按注册表的顺序补满。
    /// 补满是为了成员只被授权了几个别的应用时，标签栏也是满的，不会只剩一个孤零零的「更多」。
    func tabTools(from usable: [ToolDescriptor]) -> [ToolDescriptor] {
        var chosen: [ToolDescriptor] = []
        func add(_ tool: ToolDescriptor) {
            if chosen.count < tabCount, !chosen.contains(where: { $0.meta.id == tool.meta.id }) { chosen.append(tool) }
        }
        for id in preferredTabIDs {
            if let tool = usable.first(where: { $0.meta.id == id }) { add(tool) }
        }
        usable.forEach(add)
        return chosen
    }
}
