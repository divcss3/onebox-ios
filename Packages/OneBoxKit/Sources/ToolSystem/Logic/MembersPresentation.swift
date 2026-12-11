import Foundation
import OneBoxCore

/// AssignableApp 是授权清单里的一项：应用的 id 与页面上的名字。
public struct AssignableApp: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// MembersPresentation 是成员名单怎么写：能授权哪些应用、一个成员授权了什么、保存时授权整体怎么拼。
/// 行为与 Web 的 `MembersPanel.vue`（`assignable`、`summary`）和 `MemberDialog.vue`（`granted`）一致。
enum MembersPresentation {
    /// assignable 是授权清单：服务器说能授权的，且这个 App 认得的（要登录、不是超管专用的），按应用注册表的顺序。
    /// 服务器上有而这里没有页面的（只收数据的接收口、只在开发机上有的影像归档）列出来没有意义。
    static func assignable(serverApps: [String], tools: [ToolMeta]) -> [AssignableApp] {
        tools
            .filter { $0.requiresAuth && !$0.superOnly && serverApps.contains($0.id) }
            .map { AssignableApp(id: $0.id, title: $0.title) }
    }

    /// summary 写一个成员被授权了哪些应用：用页面上的名字、按注册表的顺序、用「、」隔开；认得的一个也没有就是「没有授权应用」。
    static func summary(of member: Member, tools: [ToolMeta]) -> String {
        let names = tools.filter { $0.requiresAuth && member.apps.contains($0.id) }.map(\.title)
        return names.isEmpty ? SystemMessages.noApps : names.joined(separator: "、")
    }

    /// granted 是保存时提交的授权：授权是整体替换，而界面只列得出自己认得的应用，
    /// 服务器记着的别的授权（看不到也改不了）原样放在最前面，不能被这次保存悄悄抹掉；其后是勾选的，按清单的顺序。
    static func granted(chosen: [String], listed: [AssignableApp]) -> [String] {
        let known = Set(listed.map(\.id))
        let hidden = chosen.filter { !known.contains($0) }
        let picked = listed.filter { chosen.contains($0.id) }.map(\.id)
        return hidden + picked
    }
}
