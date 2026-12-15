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

    /// narrowWidth 与 mediumMinWidth 对应 Web 的 7rem 与 14rem 起点（约 90 pt / 224 pt）。
    public static let narrowWidth: CGFloat = 90
    public static let mediumMinWidth: CGFloat = 224

    /// fieldRows 把一组字段切成横排或单行的行，供表单布局用。
    public static func fieldRows(for fields: [SettingFieldModel]) -> [SettingFieldRow] {
        var rows: [SettingFieldRow] = []
        var index = 0
        while index < fields.count {
            let field = fields[index]
            let width = SettingLayout.width(for: field.id)
            if width == .full {
                rows.append(.single(field))
                index += 1
                continue
            }
            if index + 1 < fields.count, SettingLayout.width(for: fields[index + 1].id) != .full {
                rows.append(.pair(field, fields[index + 1]))
                index += 2
                continue
            }
            rows.append(.single(field))
            index += 1
        }
        return rows
    }
}

/// SettingFieldRow 是表单里的一行：一个满宽或中窄字段，或并排两个。
public enum SettingFieldRow: Identifiable {
    case single(SettingFieldModel)
    case pair(SettingFieldModel, SettingFieldModel)

    public var id: String {
        switch self {
        case .single(let field): field.id
        case .pair(let left, let right): "\(left.id)+\(right.id)"
        }
    }
}
