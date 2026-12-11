import SwiftUI
import Testing

@testable import OneBoxDesign

/// 「只在用户看得见的时候干活」的判定与它的状态机：视图里只是把环境值喂给它，所以规则在这里测。
struct ToolRunGateTests {
    @Test("App 不在后台、标签又是当前的，才算在跑；下拉通知中心的 .inactive 不算进后台")
    func runningNeedsForegroundAndTheCurrentTab() {
        #expect(ToolRunGate.isRunning(scenePhase: .active, isActive: true))
        #expect(ToolRunGate.isRunning(scenePhase: .inactive, isActive: true))
        #expect(!ToolRunGate.isRunning(scenePhase: .background, isActive: true))
        #expect(!ToolRunGate.isRunning(scenePhase: .active, isActive: false))
        #expect(!ToolRunGate.isRunning(scenePhase: .background, isActive: false))
    }

    @Test("第一次看得见是开始，之后每次重新看得见是继续")
    func firstVisibleStartsAndLaterOnesResume() {
        var gate = ToolRunGate()
        #expect(gate.update(running: true) == .start)
        #expect(gate.update(running: false) == .pause)
        #expect(gate.update(running: true) == .resume)
        #expect(gate.update(running: false) == .pause)
        #expect(gate.update(running: true) == .resume)
    }

    @Test("状态没变就不重复动作：同一个值来两次，只动一次")
    func repeatedValuesDoNothing() {
        var gate = ToolRunGate()
        #expect(gate.update(running: true) == .start)
        #expect(gate.update(running: true) == nil)
        #expect(gate.update(running: false) == .pause)
        #expect(gate.update(running: false) == nil)
    }

    @Test("还没开始时先被藏起来：什么也不做，等第一次看得见才开始")
    func hiddenBeforeTheFirstStartWaits() {
        var gate = ToolRunGate()
        #expect(gate.update(running: false) == nil)
        #expect(gate.update(running: true) == .start)
        #expect(gate.update(running: false) == .pause)
    }
}
