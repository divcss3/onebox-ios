import Foundation
import OneBoxCore

/// EtfTone 是纳指 ETF 里一个数的颜色：涨跌色只给增长与含金量；缺数据用次要色；溢价与费率就是正文色。
public enum EtfTone: Sendable, Equatable {
    case rise, fall, ink, soft
}

/// FundEtfFormat 是纳指 ETF 对比里数字、名称与日期的写法，口径逐条对应 Web 的 `etfFormat.ts`：两个客户端对同一个数该写出同一串字。
public enum FundEtfFormat {
    /// pct 是百分数：带正负号、两位小数，如「+9.38%」；用于净值增长率与溢价率。没有数写破折号。
    public static func pct(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Format.noFigure }
        return signedBody(value) + "%"
    }

    /// point 是百分点：带正负号、两位小数、不带 %，如「-0.83」；用于含金量。
    public static func point(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Format.noFigure }
        return signedBody(value)
    }

    /// fee 是费率：不带正负号的两位小数，如「0.65%」。
    public static func fee(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Format.noFigure }
        return FundFormat.money(value) + "%"
    }

    /// nav 是单位净值：四位小数。
    public static func nav(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Format.noFigure }
        let body = Format.grouped(abs(value), minFraction: 4, maxFraction: 4)
        return value < 0 ? "-" + body : body
    }

    /// tone 是一个数的颜色：没有数用次要色，其余按正负，零用正文色。
    /// 看的是原值而不是写出来的字：-0.004 写成「0.00%」，仍按负数上色，与 Web 一致。
    public static func tone(_ value: Double?) -> EtfTone {
        guard let value, value.isFinite else { return .soft }
        if value > 0 { return .rise }
        if value < 0 { return .fall }
        return .ink
    }

    /// shortName 把「嘉实纳斯达克100ETF」写成「嘉实」；不以这串字结尾的名字原样返回。
    public static func shortName(_ name: String) -> String {
        let suffix = "纳斯达克100ETF"
        return name.hasSuffix(suffix) ? String(name.dropLast(suffix.count)) : name
    }

    /// shortDate 把「2026-10-22」写成「10-22」；不是这个格式就原样返回。
    public static func shortDate(_ iso: String) -> String {
        let chars = Array(iso)
        guard chars.count == 10, chars[4] == "-", chars[7] == "-" else { return iso }
        let digitSlots = [0, 1, 2, 3, 5, 6, 8, 9]
        guard digitSlots.allSatisfy({ chars[$0].isASCII && chars[$0].isNumber }) else { return iso }
        return String(chars[5...9])
    }

    /// oddDate 是某只基金的净值日与整体不一致时它自己的日期（如「10-21」）；一致或缺失时是 nil。
    public static func oddDate(_ date: String, expected: String) -> String? {
        !date.isEmpty && date != expected ? shortDate(date) : nil
    }

    /// winners 是拿到某个奖项的基金；并列时都在。
    public static func winners(_ items: [EtfItem], award: EtfAward) -> [EtfItem] {
        items.filter { $0.awards.contains(award) }
    }

    /// signedBody 是带正负号的两位小数；四舍五入成 0.00 的不带号。
    private static func signedBody(_ value: Double) -> String {
        let body = Format.grouped(abs(value), minFraction: 2, maxFraction: 2)
        if body == "0.00" { return body }
        return (value < 0 ? "-" : "+") + body
    }
}

extension EtfAward {
    /// label 是奖项的名字，写在顶部的得奖块与每张卡片的徽标上。
    public var label: String {
        switch self {
        case .bestReal: FundEtfMessages.awardBestReal
        case .lowestPremium: FundEtfMessages.awardLowestPremium
        case .lowestFee: FundEtfMessages.awardLowestFee
        }
    }
}
