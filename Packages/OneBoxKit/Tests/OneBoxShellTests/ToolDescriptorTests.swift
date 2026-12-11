import OneBoxCore
import SwiftUI
import Testing

@testable import OneBoxShell

/// 数调用次数用：根视图工厂是主线程隔离的闭包，不能捕获可变的局部变量。
@MainActor
private final class Counter {
    var value = 0
}

@MainActor
@Test("ToolDescriptor 带着元数据，根视图要到被打开时才构造")
func descriptorBuildsItsRootOnDemand() {
    let counter = Counter()
    let meta = ToolMeta(id: "files", title: "文件管理", requiresAuth: true, superOnly: false, landing: false)
    let descriptor = ToolDescriptor(
        meta: meta,
        makeRoot: {
            counter.value += 1
            return AnyView(Text("文件管理"))
        }
    )

    #expect(descriptor.meta == meta)
    #expect(counter.value == 0)

    _ = descriptor.makeRoot()
    _ = descriptor.makeRoot()
    #expect(counter.value == 2)
}
