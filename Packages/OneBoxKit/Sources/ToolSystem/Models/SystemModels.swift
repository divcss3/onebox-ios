import Foundation

/// SettingKind 是设置项的取值类型：`secret` 的校验比 `text` 严（只允许可见的 ASCII），界面上两者一样直接显示当前的值。
/// 服务器将来加了页面不认识的类型，按文本对待：能显示、能改，不至于整份设置读不出来。
public enum SettingKind: String, Sendable, Equatable, Decodable {
    case text, secret

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SettingKind(rawValue: raw) ?? .text
    }
}

/// SettingItem 是 `GET /api/system/settings` 里的一个设置项。
public struct SettingItem: Sendable, Equatable, Identifiable, Decodable {
    public let key: String
    public let label: String
    public let description: String
    public let kind: SettingKind
    /// value 是当前生效的值：保存过的，否则是默认值（没有默认值的为空）；密钥也带着。
    public let value: String
    /// defaultValue 是目录里的默认值，没有默认值是空串。
    public let defaultValue: String
    /// optionsFrom 非空时，输入框旁多一个候选项菜单，候选项向 `/api/system/options/<这个名字>` 取；候选项只是参考，不约束输入。
    public let optionsFrom: String
    /// configured 表示管理员保存过值；据此区分「正在用默认值」和「保存过」。
    public let configured: Bool
    public let updatedAt: String
    public let updatedBy: String

    public var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, description, kind, value, configured
        case defaultValue = "default"
        case optionsFrom = "options_from"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
    }
}

/// SettingGroup 是设置页上的一组：一组相关的设置项。
public struct SettingGroup: Sendable, Equatable, Identifiable, Decodable {
    public let id: String
    public let title: String
    public let description: String
    /// balance 为真时组的顶部显示账户余额，向 `/api/system/balance/<id>` 取。
    public let balance: Bool
    /// test 为真时组的底部显示「发送测试」，向 `POST /api/system/test/<id>` 提交。
    public let test: Bool
    public let settings: [SettingItem]

    enum CodingKeys: String, CodingKey {
        case id, title, description, balance, test, settings
    }
}

/// SettingsPayload 是读取与保存都返回的东西：设置此刻的完整状态。
public struct SettingsPayload: Sendable, Equatable, Decodable {
    public let groups: [SettingGroup]

    enum CodingKeys: String, CodingKey {
        case groups
    }
}

/// SettingsChange 是 `PUT /api/system/settings` 的请求体：只动写到的项；没写的那一边不出现在请求里。
public struct SettingsChange: Sendable, Equatable, Encodable {
    /// values 保存新值（键 → 值）。
    public var values: [String: String]?
    /// resets 清除保存过的值：文本回到默认值，密钥回到未设置。输入框清空后保存就是这个。
    public var resets: [String]?

    public init(values: [String: String]? = nil, resets: [String]? = nil) {
        self.values = values
        self.resets = resets
    }

    enum CodingKeys: String, CodingKey {
        case values = "set"
        case resets = "reset"
    }
}

/// LookupState 是余额、候选项与发送测试这几处「向外面现查」的结果：查到了、还没设 Key、没查成（原因写在 `message`）。
/// 服务器将来多出别的状态，按没查成对待：宁可提示有问题，也不把不认识的状态当成功。
public enum LookupState: String, Sendable, Equatable, Decodable {
    case ok
    case noKey = "no_key"
    case failed

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = LookupState(rawValue: raw) ?? .failed
    }
}

/// OptionChoice 是候选项菜单里的一项：`value` 是保存进设置的值，`label` 是给人看的名字。
public struct OptionChoice: Sendable, Equatable, Identifiable, Decodable {
    public let value: String
    public let label: String

    public var id: String { value }

    enum CodingKeys: String, CodingKey {
        case value, label
    }
}

/// OptionsPayload 是 `GET /api/system/options/:name` 的回答。
public struct OptionsPayload: Sendable, Equatable, Decodable {
    public let state: LookupState
    public let options: [OptionChoice]
    public let message: String
    public let checkedAt: String

    enum CodingKeys: String, CodingKey {
        case state, options, message
        case checkedAt = "checked_at"
    }
}

/// BalanceEntry 是余额里的一项；`value` 是服务器已经排好版的文字，如 ¥12.34、$0.50 或「无」。
public struct BalanceEntry: Sendable, Equatable, Identifiable, Decodable {
    public let label: String
    public let value: String

    public var id: String { label }

    enum CodingKeys: String, CodingKey {
        case label, value
    }
}

/// BalancePayload 是 `GET /api/system/balance/:group` 的回答：一个服务商的账户余额。
public struct BalancePayload: Sendable, Equatable, Decodable {
    public let state: LookupState
    public let items: [BalanceEntry]
    public let message: String
    public let checkedAt: String

    enum CodingKeys: String, CodingKey {
        case state, items, message
        case checkedAt = "checked_at"
    }
}

/// TestPayload 是 `POST /api/system/test/:group` 的回答：「发送测试」的结果。发不出去不是接口出错，原因写在 `message`。
public struct TestPayload: Sendable, Equatable, Decodable {
    public let state: LookupState
    public let message: String
    public let checkedAt: String

    enum CodingKeys: String, CodingKey {
        case state, message
        case checkedAt = "checked_at"
    }
}

/// Member 是超管添加的一个成员：能登录，但只能用被授权的应用。
public struct Member: Sendable, Equatable, Identifiable, Decodable {
    public let id: Int
    public let email: String
    /// apps 是被授权的应用 id；一个也没授权时是空数组。服务器记着的、这个 App 里没有页面的应用（如影像归档）也在里面。
    public let apps: [String]
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, email, apps
        case createdAt = "created_at"
    }
}

/// MembersPayload 是成员名单的当前状态：读取和每次修改之后都返回它，页面不用再读一次。
public struct MembersPayload: Sendable, Equatable, Decodable {
    /// superEmail 是超管自己的邮箱：永远在名单最前面，不能改也不能删。
    public let superEmail: String
    public let members: [Member]
    /// apps 是服务器说可以授权的应用 id，顺序与注册表一致；页面只列得出它认识的。
    public let apps: [String]

    enum CodingKeys: String, CodingKey {
        case superEmail = "super"
        case members, apps
    }
}

/// MemberCreation 是 `POST /api/system/members` 的请求体：新成员的邮箱与一开始授权的应用。
struct MemberCreation: Sendable, Equatable, Encodable {
    let email: String
    let apps: [String]

    enum CodingKeys: String, CodingKey {
        case email, apps
    }
}

/// MemberGrant 是 `PUT /api/system/members/:id` 的请求体：授权是整体替换，不是增量。
struct MemberGrant: Sendable, Equatable, Encodable {
    let apps: [String]

    enum CodingKeys: String, CodingKey {
        case apps
    }
}
