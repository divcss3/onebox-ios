/// Identity 是服务器认出来的「现在登录的是谁」，以及他能用哪些应用。
///
/// 角色的规则照搬 Web（`stores/auth.ts`）：只有一个超级管理员，能用全部应用；成员只能用超管授权给他的应用；
/// 这里只决定界面上显示什么，真正把关的是服务器：没授权的接口一律回 404。
public struct Identity: Sendable, Equatable, Hashable {
    public let email: String
    /// isSuper 为真是唯一的超级管理员。
    public let isSuper: Bool
    /// apps 是成员被授权的应用 id；超管不看授权表，所以恒为空。
    public let apps: [String]
    /// canLogout 表示这个身份有没有会话可以结束：内网身份与上游核实的身份不是会话，没有退出可言。
    public let canLogout: Bool

    /// init 收服务器说的角色：老版本的服务器没有 `super` 字段，名单里的人当时就是全权限，所以没说按超管算；
    /// 超管说了授权也丢掉；成员没说授权就是一个也没有。
    public init(email: String, canLogout: Bool, isSuper: Bool? = nil, apps: [String]? = nil) {
        let isSuper = isSuper != false
        self.email = email
        self.canLogout = canLogout
        self.isSuper = isSuper
        self.apps = isSuper ? [] : (apps ?? [])
    }

    /// canUse 判断能不能用应用 `id`：超管都能；成员要被授权，而超管专用的（`superOnly`）成员一律不能，授权里写了也不算。
    public func canUse(_ id: String, superOnly: Bool = false) -> Bool {
        if isSuper { return true }
        return !superOnly && apps.contains(id)
    }

    /// entry 是登录的人打开根地址该去哪：落地应用，他用不了它（成员没被授权）就去第一个用得了的私有应用，按清单顺序。
    /// 清单里没有落地应用，或一个也用不了，返回 nil，人就停在首页（首页说明没有可用的应用）。
    public func entry(in tools: [ToolMeta]) -> ToolMeta? {
        guard let landing = tools.first(where: \.landing) else { return nil }
        let entries = tools.filter(\.requiresAuth)
        let usable = { (tool: ToolMeta) in canUse(tool.id, superOnly: tool.superOnly) }
        return entries.first { $0.id == landing.id && usable($0) } ?? entries.first(where: usable)
    }
}
