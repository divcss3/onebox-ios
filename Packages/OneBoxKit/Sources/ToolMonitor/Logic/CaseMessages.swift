import Foundation

/// CaseMessages 是「机箱温度」一节上固定的中文，与 Web 的 `CaseSection.vue`、`caseTemperature.ts`、`constants.ts` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web。
public enum CaseMessages {
    public static let title = "机箱温度"
    public static let subtitle = "· 机箱内的温湿度传感器"
    public static let rangeLabel = "机箱温度的时间范围"
    public static let rangeDay = "24 小时"
    public static let rangeThreeDays = "3 天"
    public static let windowDay = "最近 24 小时"
    public static let windowThreeDays = "最近 3 天"

    public static let loadFailureTitle = "无法读取机箱温度"
    public static let refreshFailureTitle = "机箱温度刷新失败"
    public static let seriesName = "机箱"
    public static let temperatureName = "温度"
    public static let humidityName = "湿度"
    public static let nowLabel = "此刻"

    /// retryNote 把失败原因和「会继续重试」接在一起。
    public static func retryNote(_ reason: String) -> String { "\(reason)，会继续自动重试" }
    public static func temperatureTitle(window: String) -> String { "温度 · \(window)" }
    public static func humidityTitle(window: String) -> String { "湿度 · \(window)" }
    /// lastReading 接在传感器读不出来的原因后面，说明最后一次读数是多久以前的。
    public static func lastReading(message: String, ago: String) -> String { "\(message)（最后一次读数：\(ago)）" }
    /// stale 在服务器说一切正常、读数却越来越旧时提醒：读传感器的循环卡住了，它自己不会再改口。
    public static func stale(duration: String) -> String { "已有 \(duration)没有读到新数据，下面的读数可能已经过期。" }
}
