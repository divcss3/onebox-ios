#if DEBUG
    import OneBoxCore
    import OneBoxDesign
    import OneBoxShell
    import SwiftUI

    /// ProbeTool 是只在 Debug 里存在的「探针」应用，专门拿来验证外壳的几处行为，本身没有任何业务：
    /// 一个能滚动的长列表（看内容滚到导航栏与标签栏下面时是否仍然清晰）、一个「未保存的改动」按钮（看退出应用时的离开确认）、
    /// 一个二级页面（看系统返回按钮可用；用 `NavigationLink(value:)` 压入，与真实应用往下推的写法一致）、一个弹出提示的按钮（看提示浮在标签栏之上）。
    /// 名字故意取得很长，用来看导航栏居中的标题被截断时不压住两侧的按钮。
    /// 它不进 `ToolRegistry`，只有启动参数 `-OneBoxOpenTool __probe` 时才会被加进应用清单，因此总是在「更多」里。
    enum ProbeTool {
        static let id = "__probe"

        static let descriptor = ToolDescriptor(
            meta: ToolMeta(
                id: id, title: "探针：一个名字特别特别长的应用，用来检查标题的截断", requiresAuth: true, superOnly: false, landing: false),
            makeRoot: { AnyView(ProbeRootView()) })
    }

    private enum ProbeRoute: Hashable {
        case detail
    }

    private struct ProbeRootView: View {
        @Environment(\.toolContext) private var context

        var body: some View {
            List {
                if let context {
                    Button(context.leaveGuard.isDirty ? "清除未保存的改动" : "制造未保存的改动") {
                        context.leaveGuard.isDirty.toggle()
                    }
                    .accessibilityIdentifier("probe.dirty")
                    Button("弹出一条提示") { context.toasts.success("探针的提示") }
                        .accessibilityIdentifier("probe.toast")
                }
                NavigationLink("二级页面", value: ProbeRoute.detail)
                    .accessibilityIdentifier("probe.detail")
                ForEach(1...40, id: \.self) { number in
                    Text("第 \(number) 行")
                }
            }
            .navigationDestination(for: ProbeRoute.self) { _ in ProbeDetailView() }
            .accessibilityIdentifier("tool.\(ProbeTool.id).root")
        }
    }

    private struct ProbeDetailView: View {
        var body: some View {
            Text("二级页面")
                .navigationTitle("二级页面")
                .navigationBarTitleDisplayMode(.inline)
                .accessibilityIdentifier("probe.detail.root")
        }
    }
#endif
