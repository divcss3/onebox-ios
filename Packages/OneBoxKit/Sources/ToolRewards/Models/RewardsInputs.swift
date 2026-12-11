import Foundation

/// ProxyInput 是账号请求体里的代理部分。字段为空（`nil`）表示不改，传空串表示清除；
/// 地址传空串等于不用代理，服务器会连端口与用户名一起去掉。
public struct ProxyInput: Encodable, Sendable, Equatable {
    public var url: String?
    public var port: Int?
    public var username: String?
    public var password: String?

    public init(url: String? = nil, port: Int? = nil, username: String? = nil, password: String? = nil) {
        self.url = url
        self.port = port
        self.username = username
        self.password = password
    }

    enum CodingKeys: String, CodingKey {
        case url, port, username, password
    }
}

/// AccountInput 是新增与修改账号的请求体，口径与 Web 的 `AccountInput` 一致：
/// 没带的字段表示不改，带空串表示清除。只有被改过的密码类字段才会带上，没动过的密码不会再发一遍。
public struct AccountInput: Encodable, Sendable, Equatable {
    public var email: String?
    public var password: String?
    public var totpSecret: String?
    public var recoveryEmail: String?
    public var geoLocale: String?
    public var langCode: String?
    public var proxy: ProxyInput?

    public init(
        email: String? = nil, password: String? = nil, totpSecret: String? = nil, recoveryEmail: String? = nil,
        geoLocale: String? = nil, langCode: String? = nil, proxy: ProxyInput? = nil
    ) {
        self.email = email
        self.password = password
        self.totpSecret = totpSecret
        self.recoveryEmail = recoveryEmail
        self.geoLocale = geoLocale
        self.langCode = langCode
        self.proxy = proxy
    }

    enum CodingKeys: String, CodingKey {
        case email, password, proxy
        case totpSecret = "totp_secret"
        case recoveryEmail = "recovery_email"
        case geoLocale = "geo_locale"
        case langCode = "lang_code"
    }
}

/// AccountSecrets 是一个账号的三项密码类内容。总览里没有它们（只有「有没有」），编辑时才单独读一次，页面上不留存。
public struct AccountSecrets: Decodable, Sendable, Equatable {
    public let password: String
    public let totpSecret: String
    public let proxyPassword: String

    public init(password: String, totpSecret: String, proxyPassword: String) {
        self.password = password
        self.totpSecret = totpSecret
        self.proxyPassword = proxyPassword
    }

    enum CodingKeys: String, CodingKey {
        case password
        case totpSecret = "totp_secret"
        case proxyPassword = "proxy_password"
    }
}

/// ScheduleInput 是保存定时运行的请求体：开启时带时间段，关闭时只有 `{"enabled":false}`。
public struct ScheduleInput: Encodable, Sendable, Equatable {
    public let enabled: Bool
    public let startHour: Int?
    public let endHour: Int?

    /// on 是开启，并带上北京时间的时间段。
    public static func on(start: Int, end: Int) -> ScheduleInput {
        ScheduleInput(enabled: true, startHour: start, endHour: end)
    }

    /// off 是关闭：不带时间段，服务器保留原来的。
    public static let off = ScheduleInput(enabled: false, startHour: nil, endHour: nil)

    enum CodingKeys: String, CodingKey {
        case enabled
        case startHour = "start_hour"
        case endHour = "end_hour"
    }
}
