import Foundation
import OneBoxCore
import Testing

@Suite("门禁令牌：形状与到期时间")
struct GateTokenTests {
    /// malformed 是各种形状不对的令牌；拼成数组放在这里而不是写进 `@Test(arguments:)`，那样类型检查器会超时。
    static let malformed: [String] = {
        let hex64 = String(repeating: "0", count: 64)
        var list: [String] = []
        list.append("")
        list.append("4102444800")
        list.append("4102444800.")
        list.append("4102444800" + hex64)
        list.append("410244480." + hex64)
        list.append("41024448000." + hex64)
        list.append("4102444800." + String(repeating: "A", count: 64))
        list.append("4102444800." + String(repeating: "g", count: 64))
        list.append("4102444800." + String(repeating: "0", count: 63))
        list.append("4102444800." + String(repeating: "0", count: 65))
        list.append("410244480x." + hex64)
        list.append(" 4102444800." + hex64)
        list.append("4102444800." + hex64 + "\n")
        list.append("٤١٠٢٤٤٤٨٠٠." + hex64)
        return list
    }()

    @Test("合法的令牌：到期时间取前缀的 Unix 秒，原文原样取回")
    func valid() throws {
        let token = try #require(GateToken(AuthFixture.gateToken))
        #expect(token.revealed == AuthFixture.gateToken)
        #expect(token.expiresAt == Date(timeIntervalSince1970: 4_102_444_800))
    }

    @Test("剩余时间按「此刻」算，过期的是负数")
    func remaining() throws {
        let token = try #require(GateToken(AuthFixture.almostExpiredGateToken))
        #expect(token.remaining(at: AuthFixture.now) == 30)
        let expired = try #require(GateToken(AuthFixture.expiredGateToken))
        #expect(expired.remaining(at: AuthFixture.now) < 0)
    }

    @Test("形状不对的都不认：位数不对、大写十六进制、没有点、前缀不是数字、多余的空白或换行、空串", arguments: malformed)
    func rejected(text: String) {
        #expect(GateToken(text) == nil)
    }

    @Test("打印令牌只看到占位：令牌是钥匙，不进日志")
    func neverPrints() throws {
        let token = try #require(GateToken(AuthFixture.gateToken))
        var dumped = ""
        dump(token, to: &dumped)
        for text in [String(describing: token), "\(token)", String(reflecting: token), dumped] {
            #expect(!text.contains(AuthFixture.gateToken))
            #expect(!text.contains(String(repeating: "0", count: 20)))
        }
    }
}
