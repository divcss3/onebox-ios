import SwiftUI

extension EnvironmentValues {
    /// toolIsActive 是这个应用页现在是不是用户正在看的那个：外壳里每个标签的内容常驻，但只有选中的一个是活动的。
    /// 默认是 true（单独预览、测试里没有外壳）。
    @Entry public var toolIsActive: Bool = true
}

/// ToolRunGate 把「App 在不在后台」与「这一页是不是当前标签」合成「该不该干活」，再把它的变化翻成要做的动作。
/// 和视图分开，所以不用起界面就能测。
struct ToolRunGate: Equatable {
    enum Action: Equatable {
        /// start 是第一次看得见：建立并开始。
        case start
        /// resume 是被藏起来之后重新看得见。
        case resume
        /// pause 是被藏起来：停掉后台的轮询，不白耗电与流量。
        case pause
    }

    private var hasStarted = false
    private var isRunning = false

    /// isRunning 判断此刻该不该干活。`.inactive`（下拉通知中心、系统弹窗）不算进后台，不停：
    /// 否则每弹一次系统窗口都要停了再起。
    static func isRunning(scenePhase: ScenePhase, isActive: Bool) -> Bool {
        scenePhase != .background && isActive
    }

    /// update 喂入最新的「该不该干活」，返回要做的动作；没变就是 nil。
    mutating func update(running: Bool) -> Action? {
        defer { isRunning = running }
        if running {
            if !hasStarted {
                hasStarted = true
                return .start
            }
            return isRunning ? nil : .resume
        }
        return isRunning ? .pause : nil
    }
}

extension View {
    /// onToolRunning 让应用页「只在看得见的时候干活」：第一次看得见时 `start`，被切走或 App 进后台时 `pause`，回来时 `resume`。
    /// 外壳用系统标签栏时各页的内容都常驻，`onAppear` 只会来一次，所以轮询的启停不能再挂在它上面。
    public func onToolRunning(
        start: @escaping @MainActor () -> Void,
        pause: @escaping @MainActor () -> Void,
        resume: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(ToolRunningModifier(start: start, pause: pause, resume: resume))
    }
}

private struct ToolRunningModifier: ViewModifier {
    let start: @MainActor () -> Void
    let pause: @MainActor () -> Void
    let resume: @MainActor () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.toolIsActive) private var toolIsActive
    @State private var gate = ToolRunGate()

    func body(content: Content) -> some View {
        content.onChange(of: ToolRunGate.isRunning(scenePhase: scenePhase, isActive: toolIsActive), initial: true) {
            _, running in
            switch gate.update(running: running) {
            case .start: start()
            case .resume: resume()
            case .pause: pause()
            case nil: break
            }
        }
    }
}
