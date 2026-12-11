import Foundation
import OneBoxCore
import Testing

@testable import ToolSystem

/// 成员名单的写法：授权清单、一个成员授权了什么、保存时授权怎么拼。
struct MembersPresentationTests {
    private func tool(_ id: String, _ title: String, requiresAuth: Bool = true, superOnly: Bool = false) -> ToolMeta {
        ToolMeta(id: id, title: title, requiresAuth: requiresAuth, superOnly: superOnly, landing: false)
    }

    // MARK: 授权清单

    @Test("清单按应用注册表的顺序，不是服务器给的顺序")
    func assignableFollowsTheRegistry() {
        let tools = [tool("files", "文件"), tool("clash", "Clash"), tool("fund", "基金")]
        let listed = MembersPresentation.assignable(serverApps: ["fund", "files", "clash"], tools: tools)
        #expect(listed.map(\.id) == ["files", "clash", "fund"])
    }

    @Test("不要登录的应用、超管专用的应用、服务器没说能授权的应用，都不在清单里")
    func assignableLeavesOutWhatCannotBeGranted() {
        let tools = [
            tool("files", "文件"), tool("system", "系统管理", superOnly: true), tool("home", "首页", requiresAuth: false),
            tool("clash", "Clash"),
        ]
        let listed = MembersPresentation.assignable(serverApps: ["files", "system", "home", "vnstat"], tools: tools)
        #expect(listed.map(\.id) == ["files"])
    }

    @Test("服务器什么都不让授权：清单是空的")
    func nothingToGrant() {
        #expect(MembersPresentation.assignable(serverApps: [], tools: registry).isEmpty)
    }

    // MARK: 名单上的一行字

    @Test("授权的应用用页面上的名字、按注册表的顺序、用顿号隔开")
    func summaryJoinsTheNames() {
        let member = Member(id: 1, email: "a@example.test", apps: ["fund", "clash"], createdAt: "")
        #expect(MembersPresentation.summary(of: member, tools: registry) == "Clash、基金")
    }

    @Test("一个都没授权，或授权的都是页面没有名字的：写「没有授权应用」")
    func summaryWhenThereIsNothingToName() {
        let none = Member(id: 1, email: "a@example.test", apps: [], createdAt: "")
        let unknown = Member(id: 2, email: "b@example.test", apps: ["meter", "exif"], createdAt: "")
        #expect(MembersPresentation.summary(of: none, tools: registry) == "没有授权应用")
        #expect(MembersPresentation.summary(of: unknown, tools: registry) == "没有授权应用")
    }

    @Test("认得的与不认得的混着：只写认得的")
    func summaryNamesOnlyWhatItKnows() {
        let member = Member(id: 1, email: "a@example.test", apps: ["exif", "files"], createdAt: "")
        #expect(MembersPresentation.summary(of: member, tools: registry) == "文件")
    }

    // MARK: 保存时的授权

    @Test("列不出来的授权在最前，其后是勾选的，按清单的顺序")
    func grantedPutsHiddenFirstThenThePickedInListOrder() {
        let granted = MembersPresentation.granted(chosen: ["fund", "meter", "files"], listed: appChoices)
        #expect(granted == ["meter", "files", "fund"])
    }

    @Test("没勾也没有隐藏的：空")
    func grantedNothing() {
        #expect(MembersPresentation.granted(chosen: [], listed: appChoices).isEmpty)
    }

    @Test("隐藏的授权保持服务器给的先后")
    func hiddenGrantsKeepTheirOrder() {
        let granted = MembersPresentation.granted(chosen: ["meter", "exif", "files"], listed: appChoices)
        #expect(granted == ["meter", "exif", "files"])
    }
}
