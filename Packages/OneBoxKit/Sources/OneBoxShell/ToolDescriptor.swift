import OneBoxCore
import SwiftUI

/// ToolDescriptor 把一个应用的元数据和它的根视图工厂放在一起，是 App 壳里注册表的一项。
public struct ToolDescriptor: Sendable {
    /// meta 是应用的纯数据，权限标志与登录后落点等逻辑只依赖它。
    public let meta: ToolMeta
    /// makeRoot 在应用被打开时才调用，造出它的根视图；注册表里列出的应用不会因此一次性全部构造。
    public let makeRoot: @MainActor () -> AnyView

    public init(meta: ToolMeta, makeRoot: @escaping @MainActor () -> AnyView) {
        self.meta = meta
        self.makeRoot = makeRoot
    }
}
