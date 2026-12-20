import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import SwiftUI
import Testing

@testable import OneBoxShell

private func meta(
    _ id: String, requiresAuth: Bool = true, superOnly: Bool = false, landing: Bool = false
) -> ToolMeta {
    ToolMeta(id: id, title: "应用 \(id)", requiresAuth: requiresAuth, superOnly: superOnly, landing: landing)
}

private func descriptors(_ metas: [ToolMeta]) -> [ToolDescriptor] {
    metas.map { ToolDescriptor(meta: $0, makeRoot: { AnyView(EmptyView()) }) }
}

/// 一份像样的注册表：币安是落地应用，文件、监控、积分、基金给成员授权，系统管理只有超管，还有一个公开工具。
private let registry: [ToolMeta] = [
    meta("files"), meta("system", superOnly: true), meta("monitor"), meta("rewards"), meta("fund"),
    meta("binance", landing: true), meta("guide", requiresAuth: false),
]

/// 标签栏优先放币安、基金、监控，与 App 里的编排一致。
private let layout = ShellLayout(
    preferredTabIDs: ["binance", "fund", "monitor"], symbols: ["binance": "bitcoinsign.circle", "fund": "chart.bar"])

private let superAdmin = Identity(email: "me@example.test", canLogout: true, isSuper: true)

private func member(_ apps: [String], canLogout: Bool = true) -> Identity {
    Identity(email: "family@example.test", canLogout: canLogout, isSuper: false, apps: apps)
}

@MainActor
private func model(
    _ identity: Identity, openToolID: String? = nil, leaveGuard: LeaveGuard = LeaveGuard(),
    logout: @escaping @MainActor () async -> Void = {}
) -> ShellModel {
    ShellModel(
        identity: identity, tools: descriptors(registry), layout: layout, openToolID: openToolID,
        leaveGuard: leaveGuard, logout: logout)
}

private func ids(_ tools: [ToolDescriptor]) -> [String] { tools.map(\.meta.id) }

@MainActor
@Suite("ShellModel：标签栏与「更多」")
struct ShellTabsTests {
    @Test("超管：标签栏是币安、基金、监控，其余按清单顺序在「更多」里；公开工具两处都没有")
    func superAdminGetsThePreferredTabs() {
        let shell = model(superAdmin)

        #expect(ids(shell.tabTools) == ["binance", "fund", "monitor"])
        #expect(ids(shell.moreTools) == ["files", "system", "rewards"])
    }

    @Test("标签的顺序跟编排走，不跟注册表走")
    func tabOrderFollowsTheLayout() {
        #expect(ids(model(member(["monitor", "fund", "binance"])).tabTools) == ["binance", "fund", "monitor"])
    }

    @Test("用得了的应用不到三个：全进标签栏，「更多」里没有应用")
    func fewToolsAllBecomeTabs() {
        let shell = model(member(["files", "rewards"]))

        #expect(ids(shell.tabTools) == ["files", "rewards"])
        #expect(shell.moreTools.isEmpty)
    }

    @Test("优先的应用只授权了一部分：先放它们，再按清单顺序补满")
    func partialPreferredTabsAreTopUpInRegistryOrder() {
        let shell = model(member(["rewards", "monitor", "files", "system"]))

        #expect(ids(shell.tabTools) == ["monitor", "files", "rewards"])
        #expect(shell.moreTools.isEmpty)
    }

    @Test("授权多于三个：多出来的进「更多」")
    func extraToolsGoToMore() {
        let shell = model(member(["files", "rewards", "monitor", "fund"]))

        #expect(ids(shell.tabTools) == ["fund", "monitor", "files"])
        #expect(ids(shell.moreTools) == ["rewards"])
    }

    @Test("超管独占的应用不给成员，授权里写了不存在的 id 也不影响")
    func unusableGrantsAreIgnored() {
        let shell = model(member(["system", "ghost", "monitor"]))

        #expect(ids(shell.tabTools) == ["monitor"])
        #expect(ids(shell.usableTools) == ["monitor"])
    }

    @Test("一个应用也没授权：没有标签，只剩「更多」")
    func noGrantsMeansNoTabs() {
        let shell = model(member([]))

        #expect(shell.tabTools.isEmpty)
        #expect(shell.moreTools.isEmpty)
        #expect(shell.selection == .more)
        #expect(shell.moreRoutes.isEmpty)
    }

    @Test("退出登录只在这个身份有会话可结束时才有")
    func logoutFollowsCanLogout() {
        #expect(model(superAdmin).showsLogout)
        #expect(!model(member(["files"], canLogout: false)).showsLogout)
    }

    @Test("交给工具的上下文带着外壳自己的离开登记、提示中心与全部已注册应用的元数据")
    func toolContextCarriesTheShellsObjects() {
        let guardian = LeaveGuard()
        let toasts = ToastCenter()
        let h = ShellHarness()
        let shell = model(superAdmin, leaveGuard: guardian)
        let server = ServerInfo(address: ServerAddress("https://box.example.test")!, version: nil)

        let context = shell.toolContext(api: h.api, server: server, toasts: toasts, images: RemoteImageCache())

        #expect(context.leaveGuard === guardian)
        #expect(context.toasts === toasts)
        #expect(context.orientation === OrientationController.shared)
        #expect(context.tools == registry)
        #expect(context.identity == superAdmin)
        #expect(context.server == server)
    }
}

@MainActor
@Suite("ShellModel：启动时落在哪")
struct ShellLandingTests {
    @Test("超管进落地应用的标签")
    func superAdminLandsOnTheLandingTab() {
        #expect(model(superAdmin).selection == .tool("binance"))
    }

    @Test("成员没被授权落地应用，就进第一个用得了的私有应用，按清单顺序")
    func memberWithoutTheLandingToolGetsTheFirstUsableOne() {
        #expect(model(member(["fund", "monitor"])).selection == .tool("monitor"))
        #expect(model(member(["rewards", "files"])).selection == .tool("files"))
    }

    @Test("启动参数指定的应用在标签栏里：选中它的标签")
    func explicitToolInTheTabBarSelectsItsTab() {
        let shell = model(superAdmin, openToolID: "fund")

        #expect(shell.selection == .tool("fund"))
        #expect(shell.moreRoutes.isEmpty)
    }

    @Test("启动参数指定的应用在「更多」里：选中「更多」并直接推入它")
    func explicitToolInMoreIsPushed() {
        let shell = model(superAdmin, openToolID: "rewards")

        #expect(shell.selection == .more)
        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        #expect(shell.morePath.count == 1)
    }

    @Test("启动参数指定的应用他用不了或不存在：按落点走")
    func unusableExplicitToolFallsBackToTheLanding() {
        #expect(model(member(["files"]), openToolID: "fund").selection == .tool("files"))
        #expect(model(member(["files"]), openToolID: "system").selection == .tool("files"))
        #expect(model(superAdmin, openToolID: "no-such-tool").selection == .tool("binance"))
        #expect(model(superAdmin, openToolID: "guide").selection == .tool("binance"))
    }
}

@MainActor
@Suite("ShellModel：「更多」里的应用与离开确认")
struct ShellMoreRoutesTests {
    @Test("退出一个推入的应用：路径清空，它留下的离开登记也清掉")
    func closingAToolResetsTheGuard() {
        let guardian = LeaveGuard()
        guardian.message = "上一个应用的话"
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)

        shell.setMoreRoutes([])

        #expect(shell.moreRoutes.isEmpty)
        #expect(shell.morePath.isEmpty)
        #expect(guardian.message == LeaveGuard.defaultMessage)
        #expect(shell.pendingLeave == nil)
    }

    @Test("有没做完的内容时被退出：路径不动，记成待确认")
    func dirtyGuardBlocksPoppingTheTool() {
        let guardian = LeaveGuard()
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)
        guardian.isDirty = true

        shell.setMoreRoutes([])

        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        #expect(shell.pendingLeave == .closeTool)
        #expect(guardian.isDirty)
    }

    @Test("自绘的返回键走同一条路：没有未完成的内容就直接退出")
    func requestCloseToolPopsWhenClean() {
        let shell = model(superAdmin, openToolID: "rewards")

        shell.requestCloseTool()

        #expect(shell.moreRoutes.isEmpty)
        #expect(shell.pendingLeave == nil)
    }

    @Test("自绘的返回键：有未完成的内容先确认，选「离开」才退出并清掉登记")
    func confirmingLeaveClosesTheTool() async {
        let guardian = LeaveGuard()
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)
        guardian.isDirty = true

        shell.requestCloseTool()
        #expect(shell.pendingLeave == .closeTool)
        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        await shell.confirmLeave()

        #expect(shell.moreRoutes.isEmpty)
        #expect(shell.morePath.isEmpty)
        #expect(shell.pendingLeave == nil)
        #expect(!guardian.isDirty)
    }

    @Test("选「继续编辑」：留在原地，登记还在")
    func cancellingLeaveStays() {
        let guardian = LeaveGuard()
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)
        guardian.isDirty = true
        shell.requestCloseTool()

        shell.cancelLeave()

        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        #expect(shell.pendingLeave == nil)
        #expect(guardian.isDirty)
    }

    @Test("「更多」里没有推入任何应用时，关闭什么也不做")
    func closingWithNothingOpenDoesNothing() {
        let shell = model(superAdmin)

        shell.requestCloseTool()

        #expect(shell.moreRoutes.isEmpty)
        #expect(shell.pendingLeave == nil)
    }

    @Test("推入应用不受离开登记影响：标签里的应用没做完时，去「更多」里开别的应用不拦")
    func openingAToolIsNeverBlocked() {
        let guardian = LeaveGuard()
        guardian.isDirty = true
        let shell = model(superAdmin, leaveGuard: guardian)

        shell.setMoreRoutes([MoreRoute(toolID: "files")])

        #expect(shell.moreRoutes == [MoreRoute(toolID: "files")])
        #expect(shell.pendingLeave == nil)
        #expect(guardian.isDirty)
    }

    @Test("「更多」的应用行推入应用，重复推同一个不叠第二层")
    func openMoreToolPushesOnce() {
        let shell = model(superAdmin)

        shell.openMoreTool("rewards")
        shell.openMoreTool("rewards")

        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        #expect(shell.morePath.count == 1)
        #expect(shell.pendingLeave == nil)
    }

    @Test("应用自己往下压的页面只是路径变长变短：不算退出，也不问")
    func pagesInsideAToolAreNotLeaving() {
        let guardian = LeaveGuard()
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)
        guardian.isDirty = true
        var deeper = NavigationPath([MoreRoute(toolID: "rewards")])
        deeper.append("logs")

        shell.setMorePath(deeper)
        #expect(shell.morePath.count == 2)
        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])

        shell.setMorePath(NavigationPath([MoreRoute(toolID: "rewards")]))
        #expect(shell.morePath.count == 1)
        #expect(shell.pendingLeave == nil)
        #expect(guardian.isDirty)
    }

    @Test("路径被弹空就是退出应用")
    func emptyPathClosesTheTool() {
        let shell = model(superAdmin, openToolID: "rewards")

        shell.setMorePath(NavigationPath())

        #expect(shell.moreRoutes.isEmpty)
        #expect(shell.morePath.isEmpty)
        #expect(shell.pendingLeave == nil)
    }

    @Test("有没做完的内容时路径被弹空：不收，记成待确认")
    func emptyPathIsBlockedByTheGuard() {
        let guardian = LeaveGuard()
        let shell = model(superAdmin, openToolID: "rewards", leaveGuard: guardian)
        guardian.isDirty = true

        shell.setMorePath(NavigationPath())

        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
        #expect(shell.morePath.count == 1)
        #expect(shell.pendingLeave == .closeTool)
    }

    @Test("没有待确认的事时 confirmLeave 什么也不做")
    func confirmWithoutPendingDoesNothing() async {
        let shell = model(superAdmin, openToolID: "rewards")

        await shell.confirmLeave()

        #expect(shell.moreRoutes == [MoreRoute(toolID: "rewards")])
    }
}

@MainActor
@Suite("ShellModel：退出登录")
struct ShellLogoutTests {
    @Test("没有未完成的内容就直接退，做的时候 isLoggingOut 为真")
    func logoutRunsRightAway() async {
        let calls = CallCounter()
        let gate = AsyncStream<Void>.makeStream()
        let shell = model(superAdmin) {
            calls.increment()
            for await _ in gate.stream { break }
        }

        let task = Task { await shell.requestLogout() }
        #expect(await eventually { shell.isLoggingOut })
        #expect(calls.count == 1)
        #expect(shell.pendingLeave == nil)
        gate.continuation.yield()
        await task.value

        #expect(!shell.isLoggingOut)
    }

    @Test("有未完成的内容时先确认，选「离开」才真的退出，只退一次")
    func dirtyGuardAsksBeforeLoggingOut() async {
        let calls = CallCounter()
        let guardian = LeaveGuard()
        guardian.isDirty = true
        let shell = model(superAdmin, leaveGuard: guardian) { calls.increment() }

        await shell.requestLogout()
        #expect(shell.pendingLeave == .logout)
        #expect(calls.count == 0)
        await shell.confirmLeave()
        await shell.confirmLeave()

        #expect(calls.count == 1)
        #expect(shell.pendingLeave == nil)
        #expect(!guardian.isDirty)
    }

    @Test("选「继续编辑」：不退出")
    func cancellingLeaveDoesNotLogOut() async {
        let calls = CallCounter()
        let guardian = LeaveGuard()
        guardian.isDirty = true
        let shell = model(superAdmin, leaveGuard: guardian) { calls.increment() }
        await shell.requestLogout()

        shell.cancelLeave()

        #expect(calls.count == 0)
    }

    @Test("正在退出时再点不会退两次")
    func logoutIsSingleFlight() async {
        let calls = CallCounter()
        let release = CallCounter()
        // 动作一直做到测试放行；放行之前不让任何一次调用结束，才分得出「被忽略」与「也在做」。
        let shell = model(superAdmin) {
            calls.increment()
            while release.count == 0 { try? await Task.sleep(for: .milliseconds(1)) }
        }

        let first = Task { await shell.requestLogout() }
        #expect(await eventually { shell.isLoggingOut })
        let second = Task { await shell.requestLogout() }
        for _ in 0..<20 { await Task.yield() }
        release.increment()
        await first.value
        await second.value

        #expect(calls.count == 1)
    }
}

@Suite("ShellLayout：符号与挑选")
struct ShellLayoutTests {
    @Test("没登记符号的应用用九宫格")
    func unknownToolsGetTheFallbackSymbol() {
        #expect(layout.symbol(for: "binance") == "bitcoinsign.circle")
        #expect(layout.symbol(for: "ghost") == ShellLayout.fallbackSymbol)
    }

    @MainActor
    @Test("标签栏里的应用个数以 tabCount 为上限")
    func tabCountCapsTheTabs() {
        let two = ShellLayout(preferredTabIDs: ["fund"], symbols: [:], tabCount: 2)
        let shell = ShellModel(
            identity: superAdmin, tools: descriptors(registry), layout: two, openToolID: nil, logout: {})

        #expect(ids(shell.tabTools) == ["fund", "files"])
        #expect(ids(shell.moreTools) == ["system", "monitor", "rewards", "binance"])
    }
}
