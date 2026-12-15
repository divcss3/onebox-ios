import Foundation

/// 设置页字段宽度的三档，与 Web `layout.ts` 的 `FieldWidth` 一致。
public enum SettingFieldWidth: Sendable, Equatable {
    case narrow, medium, full
}

/// SettingLayout 管管理页字段宽度：未登记的键默认满宽。
public enum SettingLayout {
    private static let widths: [String: SettingFieldWidth] = [
        "backup.interval_hours": .narrow,
        "backup.keep_count": .narrow,
        "clash.subscription_interval_hours": .narrow,
        "deepseek.model": .medium,
        "openrouter.model": .medium,
        "meter.mqtt_listen": .medium,
        "meter.mqtt_username": .medium,
        "meter.mqtt_password": .medium,
        "bark.device_key": .medium,
    ]

    /// 与后端目录一致的键清单，供守卫测试核对每项都有档位。
    public static let catalogSettingKeys: [String] = [
        "deepseek.api_key",
        "deepseek.model",
        "deepseek.price_hit_idle",
        "deepseek.price_hit_peak",
        "deepseek.price_miss_idle",
        "deepseek.price_miss_peak",
        "deepseek.price_out_idle",
        "deepseek.price_out_peak",
        "deepseek.peak_days",
        "deepseek.peak_hours",
        "deepseek.holiday_url",
        "openrouter.api_key",
        "openrouter.model",
        "backup.google_client_id",
        "backup.google_client_secret",
        "backup.google_refresh_token",
        "backup.passphrase",
        "backup.interval_hours",
        "backup.keep_count",
        "tencent-map.key",
        "tencent-map.secret_key",
        "agent.workdir",
        "clash.controller",
        "clash.secret",
        "clash.delay_url",
        "clash.subscription_url",
        "clash.subscription_interval_hours",
        "binance.cloud_url",
        "binance.hmac_secret",
        "binance.api_key",
        "binance.api_secret",
        "binance.proxy_url",
        "bark.server",
        "bark.device_key",
        "vnstat.token",
        "meter.mqtt_listen",
        "meter.mqtt_username",
        "meter.mqtt_password",
        "ios.ipa_url",
        "ios.public_url",
        "ios.bundle_id",
    ]

    public static func width(for key: String) -> SettingFieldWidth {
        widths[key] ?? .full
    }

    /// narrowBoxWidth 与 mediumBoxWidth 是窄、中两档的输入框在「标签在左、框在右」一行里的宽（pt）：
    /// 窄档放得下 `24`、`168` 这样的数字，中档放得下一个模型名或 `0.0.0.0:1883`；比 Web 的 7rem、14rem 略窄，给左边的标签多留一点。
    public static let narrowBoxWidth: CGFloat = 96
    public static let mediumBoxWidth: CGFloat = 220

    /// placement 决定一个设置项在表单里怎么排：窄、中两档的短值是标签在左、框在右的一行，
    /// 其余都是标签在上、框占满一行。带候选项菜单的字段（框里要给箭头留位置，值常是一长串名字）与密钥
    /// （等宽字一格十来 pt，22 位的设备密钥在中档的框里就被截成省略号，而输入框要把值直接给人看全）也是满行；
    /// 一行放得下才并排的两格表单在手机的宽度上只会把标签挤成几行，所以不并排。
    public static func placement(for key: String, isListed: Bool, isSecret: Bool = false) -> SettingFieldPlacement {
        if isListed || isSecret { return .stacked }
        switch width(for: key) {
        case .narrow: return .inline(boxWidth: narrowBoxWidth)
        case .medium: return .inline(boxWidth: mediumBoxWidth)
        case .full: return .stacked
        }
    }
}

/// SettingFieldPlacement 是一个设置项的输入框与标签的排法，界面层再把它换成 `FieldLayout`。
public enum SettingFieldPlacement: Sendable, Equatable {
    /// inline 是标签在左、框在右取固定的宽。
    case inline(boxWidth: CGFloat)
    /// stacked 是标签在上、框占满一行。
    case stacked
}
