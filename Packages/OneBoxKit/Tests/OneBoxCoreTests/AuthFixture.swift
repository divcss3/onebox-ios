import Foundation

/// AuthFixture 是认证测试共用的假值：全是一眼看出是假的，没有任何真实的口令、令牌或邮箱。
enum AuthFixture {
    static let server = "https://box.example.test"
    static let host = "box.example.test"
    static let secret = "FixtureSecret_0000000001"
    static let otherSecret = "FixtureSecret_0000000002"
    static let email = "me@example.test"
    static let code = "123456"

    /// now 是测试里的「此刻」（2026-12-07 UTC 零点）；门禁令牌的到期时间都相对它来造。
    static let now = Date(timeIntervalSince1970: 1_796_601_600)

    /// makeGateToken 造一个形状合法的假门禁令牌：十位到期时间（Unix 秒）、一个点、六十四位小写十六进制。
    static func makeGateToken(expiring unix: Int, fill: Character) -> String {
        "\(unix)." + String(repeating: fill, count: 64)
    }

    /// 一个很久以后才到期的令牌（2100 年），和它被服务器续期后的新令牌。
    static let gateToken = makeGateToken(expiring: 4_102_444_800, fill: "0")
    static let renewedGateToken = makeGateToken(expiring: 4_102_531_200, fill: "1")
    static let otherGateToken = makeGateToken(expiring: 4_102_444_801, fill: "2")
    /// 已经过期的令牌。
    static let expiredGateToken = makeGateToken(expiring: 1_700_000_000, fill: "3")
    /// 还有 30 秒就到期的令牌（不足 60 秒，要换新的）。
    static let almostExpiredGateToken = makeGateToken(expiring: Int(now.timeIntervalSince1970) + 30, fill: "4")

    static let sessionToken = "FixtureSession_0000000000000001"
    static let otherSessionToken = "FixtureSession_0000000000000002"

    /// link 拼一条敲门链接。
    static func link(_ origin: String = server, secret: String = secret, suffix: String = "") -> String {
        origin + "/" + secret + suffix
    }
}
