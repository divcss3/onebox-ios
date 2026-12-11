import OneBoxCore
import Testing

@Suite("身份：能用哪个应用，登录后进哪里")
struct IdentityTests {
    /// 与 Web 注册表同形：一个超管专用的、一个落地的、一个普通的私有应用，外加一个公开应用。
    static let tools = [
        ToolMeta(id: "files", title: "文件", requiresAuth: true, superOnly: false, landing: false),
        ToolMeta(id: "system", title: "系统管理", requiresAuth: true, superOnly: true, landing: false),
        ToolMeta(id: "binance", title: "币安", requiresAuth: true, superOnly: false, landing: true),
        ToolMeta(id: "tips", title: "小提示", requiresAuth: false, superOnly: false, landing: false),
    ]

    static let admin = Identity(email: AuthFixture.email, canLogout: true, isSuper: true)
    static func member(_ apps: [String]) -> Identity {
        Identity(email: AuthFixture.email, canLogout: true, isSuper: false, apps: apps)
    }

    // MARK: canUse

    @Test("超管什么都能用，包括超管专用的")
    func superCanUseEverything() {
        #expect(Self.admin.canUse("files"))
        #expect(Self.admin.canUse("system", superOnly: true))
        #expect(Self.admin.canUse("没登记过的应用"))
    }

    @Test("成员只能用被授权的；授权里写了超管专用的应用也不算")
    func memberNeedsAGrant() {
        let member = Self.member(["files", "system"])
        #expect(member.canUse("files"))
        #expect(!member.canUse("binance"))
        #expect(!member.canUse("system", superOnly: true))
        #expect(member.canUse("system"))  // 没标超管专用时，授权就是授权
    }

    @Test("一个应用也没授权的成员什么都用不了")
    func memberWithoutGrants() {
        #expect(!Self.member([]).canUse("files"))
    }

    // MARK: 服务器说的角色

    @Test("服务器没说是不是超管（老版本）：名单里的人当时就是全权限，按超管算")
    func missingSuperMeansSuper() {
        let old = Identity(email: AuthFixture.email, canLogout: true, isSuper: nil, apps: nil)
        #expect(old.isSuper)
        #expect(old.canUse("system", superOnly: true))
    }

    @Test("超管不看授权表，说了也丢掉；成员没说授权就是空")
    func rolesAreNormalised() {
        let admin = Identity(email: AuthFixture.email, canLogout: true, isSuper: true, apps: ["files"])
        #expect(admin.apps.isEmpty)
        let member = Identity(email: AuthFixture.email, canLogout: false, isSuper: false, apps: nil)
        #expect(!member.isSuper)
        #expect(member.apps.isEmpty)
        #expect(!member.canLogout)
    }

    // MARK: 登录后进哪里（entry）

    @Test("超管：落地应用可用，就进它")
    func superLandsOnLanding() {
        #expect(Self.admin.entry(in: Self.tools)?.id == "binance")
    }

    @Test("成员被授权了落地应用：进它")
    func memberWithLanding() {
        #expect(Self.member(["files", "binance"]).entry(in: Self.tools)?.id == "binance")
    }

    @Test("成员没被授权落地应用：进第一个用得了的私有应用，按清单顺序")
    func memberFallsBackToFirstUsable() {
        #expect(Self.member(["binance", "files"]).entry(in: Self.tools)?.id == "binance")
        #expect(Self.member(["files"]).entry(in: Self.tools)?.id == "files")
    }

    @Test("成员一个应用也没授权：没有去处，停在首页")
    func memberWithoutGrantsHasNoEntry() {
        #expect(Self.member([]).entry(in: Self.tools) == nil)
    }

    @Test("成员只授权了超管专用的应用：同样没有去处")
    func memberWithOnlySuperOnlyGrant() {
        #expect(Self.member(["system"]).entry(in: Self.tools) == nil)
    }

    @Test("清单里没有落地应用：没有去处，哪怕有应用可用（登录后没有首页只是落地应用的特权）")
    func noLandingTool() {
        let tools = Self.tools.map {
            ToolMeta(id: $0.id, title: $0.title, requiresAuth: $0.requiresAuth, superOnly: $0.superOnly, landing: false)
        }
        #expect(Self.admin.entry(in: tools) == nil)
    }

    @Test("公开应用不算去处：只在登录后才有的私有应用里挑")
    func publicToolsAreNotEntries() {
        let tools = [
            ToolMeta(id: "tips", title: "小提示", requiresAuth: false, superOnly: false, landing: false),
            ToolMeta(id: "binance", title: "币安", requiresAuth: true, superOnly: false, landing: true),
        ]
        #expect(Self.member(["tips"]).entry(in: tools) == nil)
    }

    @Test("清单是空的：没有去处")
    func emptyList() {
        #expect(Self.admin.entry(in: []) == nil)
    }
}
