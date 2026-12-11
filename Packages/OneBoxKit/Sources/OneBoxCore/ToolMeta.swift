/// ToolMeta 是一个应用的元数据，字段与 Web 注册表里的同名字段逐项对应（`scripts/ios-parity.test.mjs` 守着）。
///
/// 它是纯数据：登录后的落点、各应用的可用性都只依赖它，所以能脱离界面单测。
public struct ToolMeta: Sendable, Equatable, Identifiable {
    /// id 与后端模块的 ID 一致：小写字母、数字和连字符。
    public let id: String
    /// title 是应用图标下面和应用页左上角显示的名字。
    public let title: String
    /// requiresAuth 为真时，应用登录后才出现在列表里；为假的是公开应用。
    public let requiresAuth: Bool
    /// superOnly 为真时，只有超级管理员能用，成员的授权里没有它。
    public let superOnly: Bool
    /// landing 为真时，登录后直接进入这个应用，登录后没有自己的首页。
    public let landing: Bool

    public init(id: String, title: String, requiresAuth: Bool, superOnly: Bool, landing: Bool) {
        self.id = id
        self.title = title
        self.requiresAuth = requiresAuth
        self.superOnly = superOnly
        self.landing = landing
    }
}
