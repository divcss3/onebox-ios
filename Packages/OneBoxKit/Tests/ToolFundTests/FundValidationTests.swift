import Foundation
import Testing

@testable import ToolFund

/// 校验规则与文案逐条对应 Web 的 `validate.ts`；这里把每个分支都走到，边界值取在刚好合格与刚好不合格的两侧。
struct FundValidationTests {
    // MARK: 把文字读成数

    @Test(
        "十进制字面量读得出：正负号、前导零、首尾空白都行",
        arguments: [
            ("12.34", 12.34), ("-1", -1), ("+5", 5), ("007", 7), ("0.5", 0.5), ("  7  ", 7), ("-0.25", -0.25),
        ])
    func parsesDecimalLiterals(input: String, expected: Double) {
        #expect(FundValidation.parseDecimal(input, label: "测试") == .value(expected))
    }

    @Test(
        "不是十进制字面量的各有各的说法：空串让人填，写法不对说格式",
        arguments: [
            ("", "请填写测试"), ("   ", "请填写测试"), ("1e3", "测试格式不正确"), ("NaN", "测试格式不正确"),
            ("1.2.3", "测试格式不正确"), ("abc", "测试格式不正确"), (".5", "测试格式不正确"), ("5.", "测试格式不正确"),
            ("+-5", "测试格式不正确"), ("1,000", "测试格式不正确"), ("１２", "测试格式不正确"),
            // 紧挨着 `0` 与 `9` 的字符不是数字。
            ("1/", "测试格式不正确"), ("1:", "测试格式不正确"), ("/1", "测试格式不正确"),
        ])
    func rejectsOtherWritings(input: String, message: String) {
        #expect(FundValidation.parseDecimal(input, label: "测试") == .failure(message))
    }

    @Test("几百位的整数写法对，却装不进双精度：说「无效」")
    func overflowIsInvalid() {
        let huge = "1" + String(repeating: "0", count: 400)
        #expect(FundValidation.parseDecimal(huge, label: "测试") == .failure("测试无效"))
    }

    @Test("不写名字时，说的是「数值」")
    func defaultLabel() {
        #expect(FundValidation.parseDecimal("") == .failure("请填写数值"))
    }

    @Test(
        "小数位按文字数：两位以内合格，三位不行；不是数的也不合格",
        arguments: [
            ("1", true), ("1.5", true), ("1.55", true), ("1.555", false), ("-3.14", true), (" 2.50 ", true),
            ("abc", false), ("", false),
        ])
    func twoDecimals(input: String, expected: Bool) {
        #expect(FundValidation.hasAtMostTwoDecimals(input) == expected)
    }

    // MARK: 基金代码与名字

    @Test(
        "基金代码是 6 位半角数字，首尾空白不算",
        arguments: [
            ("000001", true), (" 000001 ", true), ("12345", false), ("1234567", false), ("00000a", false),
            ("", false), ("０００００１", false),
            // 紧挨着 `0` 与 `9` 的两个字符：区间的两端写错一位就会放进来。
            ("00000/", false), ("00000:", false), ("/00000", false),
        ])
    func fundCode(input: String, ok: Bool) {
        #expect((FundValidation.fundCode(input) == nil) == ok)
        if !ok { #expect(FundValidation.fundCode(input) == "基金代码为 6 位数字") }
    }

    @Test("名字可以留空；填了就是 1 到 60 个字符，按 UTF-16 单元数（与 Web 的 length 一致）")
    func nameLength() {
        #expect(FundValidation.nameOptional("") == nil)
        #expect(FundValidation.nameOptional("   ") == nil)
        #expect(FundValidation.nameOptional(String(repeating: "基", count: 60)) == nil)
        #expect(FundValidation.nameOptional(String(repeating: "基", count: 61)) == "名称长度为 1–60 个字符")
        // 一个表情占两个 UTF-16 单元：30 个正好 60，31 个是 62。
        #expect(FundValidation.nameOptional(String(repeating: "😀", count: 30)) == nil)
        #expect(FundValidation.nameOptional(String(repeating: "😀", count: 31)) == "名称长度为 1–60 个字符")
    }

    @Test("改名时名字不能留空，空白也不行")
    func nameRequired() {
        #expect(FundValidation.nameRequired("") == "名称长度为 1–60 个字符")
        #expect(FundValidation.nameRequired("   ") == "名称长度为 1–60 个字符")
        #expect(FundValidation.nameRequired(" 示例基金 ") == nil)
        #expect(FundValidation.nameRequired(String(repeating: "基", count: 61)) == "名称长度为 1–60 个字符")
    }

    // MARK: 份额与持有收益

    @Test("持有份额：留空合格；0 到 10 亿含两端；写法不对说「持有份额…」")
    func sharesOptional() {
        #expect(FundValidation.sharesOptional("") == .empty)
        #expect(FundValidation.sharesOptional("0") == .ok(0))
        #expect(FundValidation.sharesOptional("1000000000") == .ok(1e9))
        #expect(FundValidation.sharesOptional("1000000001") == .fail("持有份额须在 0 到 10 亿之间"))
        #expect(FundValidation.sharesOptional("-1") == .fail("持有份额须在 0 到 10 亿之间"))
        #expect(FundValidation.sharesOptional("abc") == .fail("持有份额格式不正确"))
    }

    @Test("持有收益：可负；绝对值不超过 10 亿，两端含")
    func holdingOptional() {
        #expect(FundValidation.holdingReturnOptional("") == .empty)
        #expect(FundValidation.holdingReturnOptional("-5.5") == .ok(-5.5))
        #expect(FundValidation.holdingReturnOptional("-1000000000") == .ok(-1e9))
        #expect(FundValidation.holdingReturnOptional("1000000000") == .ok(1e9))
        #expect(FundValidation.holdingReturnOptional("1000000001") == .fail("持有收益绝对值不能超过 10 亿"))
        #expect(FundValidation.holdingReturnOptional("-1000000001") == .fail("持有收益绝对值不能超过 10 亿"))
        #expect(FundValidation.holdingReturnOptional("x") == .fail("持有收益格式不正确"))
    }

    @Test("添加时份额与持有收益要自洽：没有份额就不能有持有收益，留空按 0 算")
    func holdingPair() {
        let message = "份额为空或 0 时，持有收益必须为 0 或留空"
        #expect(FundValidation.addFundHoldingPair(shares: 0, holding: 10) == message)
        #expect(FundValidation.addFundHoldingPair(shares: nil, holding: 10) == message)
        #expect(FundValidation.addFundHoldingPair(shares: nil, holding: -3) == message)
        #expect(FundValidation.addFundHoldingPair(shares: 0, holding: 0) == nil)
        #expect(FundValidation.addFundHoldingPair(shares: 0, holding: nil) == nil)
        #expect(FundValidation.addFundHoldingPair(shares: nil, holding: nil) == nil)
        #expect(FundValidation.addFundHoldingPair(shares: 5, holding: 10) == nil)
    }

    // MARK: 定投

    @Test("每日定投（添加时可留空）：最多两位小数，0 到 10 万含两端")
    func dcaOptional() {
        #expect(FundValidation.dcaOptional("") == .empty)
        #expect(FundValidation.dcaOptional("100") == .ok(100))
        #expect(FundValidation.dcaOptional("100.5") == .ok(100.5))
        #expect(FundValidation.dcaOptional("0") == .ok(0))
        #expect(FundValidation.dcaOptional("100000") == .ok(100_000))
        #expect(FundValidation.dcaOptional("100000.01") == .fail("定投金额须在 0 到 100000 之间"))
        #expect(FundValidation.dcaOptional("-1") == .fail("定投金额须在 0 到 100000 之间"))
        #expect(FundValidation.dcaOptional("100.555") == .fail("定投金额最多两位小数"))
        #expect(FundValidation.dcaOptional("abc") == .fail("每日定投格式不正确"))
    }

    @Test("定投（改定投时必填）：空着要说，0 表示关闭")
    func dcaRequired() {
        #expect(FundValidation.dcaRequired("") == .fail("请填写定投金额"))
        #expect(FundValidation.dcaRequired("0") == .ok(0))
        #expect(FundValidation.dcaRequired("12.34") == .ok(12.34))
        #expect(FundValidation.dcaRequired("1.234") == .fail("定投金额最多两位小数"))
        #expect(FundValidation.dcaRequired("100001") == .fail("定投金额须在 0 到 100000 之间"))
        #expect(FundValidation.dcaRequired("x") == .fail("定投金额格式不正确"))
    }

    // MARK: 校准

    @Test("校准：两项都要填；先看份额，份额有错就不再看持有收益")
    func calibrateOrder() {
        #expect(FundValidation.calibrate(shares: "", holding: "1") == .init(sharesError: "请填写持有份额"))
        #expect(FundValidation.calibrate(shares: "", holding: "") == .init(sharesError: "请填写持有份额"))
        #expect(FundValidation.calibrate(shares: "abc", holding: "1") == .init(sharesError: "持有份额格式不正确"))
        #expect(FundValidation.calibrate(shares: "-1", holding: "1") == .init(sharesError: "持有份额须在 0 到 10 亿之间"))
        #expect(
            FundValidation.calibrate(shares: "1000000001", holding: "1")
                == .init(sharesError: "持有份额须在 0 到 10 亿之间"))
        #expect(FundValidation.calibrate(shares: "100", holding: "") == .init(holdingError: "请填写持有收益"))
        #expect(FundValidation.calibrate(shares: "100", holding: "x") == .init(holdingError: "持有收益格式不正确"))
        #expect(
            FundValidation.calibrate(shares: "100", holding: "-1000000001")
                == .init(holdingError: "持有收益绝对值不能超过 10 亿"))
    }

    @Test("校准：份额为 0 时持有收益只能是 0；其余合格的给出两个数")
    func calibrateValues() {
        #expect(FundValidation.calibrate(shares: "0", holding: "5") == .init(holdingError: "份额为 0 时持有收益必须是 0"))
        #expect(FundValidation.calibrate(shares: "0", holding: "-5") == .init(holdingError: "份额为 0 时持有收益必须是 0"))
        #expect(FundValidation.calibrate(shares: "0", holding: "0") == .init(shares: 0, holding: 0))
        #expect(FundValidation.calibrate(shares: "100", holding: "-10") == .init(shares: 100, holding: -10))
        #expect(
            FundValidation.calibrate(shares: "1000000000", holding: "-1000000000")
                == .init(shares: 1e9, holding: -1e9))
    }

    // MARK: 买入与卖出

    @Test("买入金额：要填、最多两位小数、大于 0 且不超过 1 亿；先看小数位再看范围")
    func buyAmount() {
        #expect(FundValidation.buyAmount("") == .fail("请填写买入金额"))
        #expect(FundValidation.buyAmount("abc") == .fail("买入金额格式不正确"))
        #expect(FundValidation.buyAmount("100") == .ok(100))
        #expect(FundValidation.buyAmount("0.01") == .ok(0.01))
        #expect(FundValidation.buyAmount("100000000") == .ok(1e8))
        #expect(FundValidation.buyAmount("100000001") == .fail("买入金额须大于 0 且不超过 1 亿元"))
        #expect(FundValidation.buyAmount("0") == .fail("买入金额须大于 0 且不超过 1 亿元"))
        #expect(FundValidation.buyAmount("-5") == .fail("买入金额须大于 0 且不超过 1 亿元"))
        #expect(FundValidation.buyAmount("100.123") == .fail("金额最多两位小数"))
        // 0.001 既超了小数位、又不大于 0：先说小数位。
        #expect(FundValidation.buyAmount("0.001") == .fail("金额最多两位小数"))
    }

    @Test("卖出份额：要填、大于 0 且不超过 10 亿份，小数位不限")
    func sellShares() {
        #expect(FundValidation.sellShares("") == .fail("请填写卖出份额"))
        #expect(FundValidation.sellShares("x") == .fail("卖出份额格式不正确"))
        #expect(FundValidation.sellShares("0") == .fail("卖出份额须大于 0 且不超过 10 亿份"))
        #expect(FundValidation.sellShares("-1") == .fail("卖出份额须大于 0 且不超过 10 亿份"))
        #expect(FundValidation.sellShares("1000000000") == .ok(1e9))
        #expect(FundValidation.sellShares("1000000001") == .fail("卖出份额须大于 0 且不超过 10 亿份"))
        #expect(FundValidation.sellShares("2.345678") == .ok(2.345678))
    }

    // MARK: 交易日期

    @Test("交易日期：留空由服务器定；写法要严格，日历上要有这一天，不能晚于服务器的今天")
    func tradeDate() {
        let today = "2026-11-20"
        #expect(FundValidation.tradeDateOptional("", today: today) == .empty)
        #expect(FundValidation.tradeDateOptional("   ", today: today) == .empty)
        #expect(FundValidation.tradeDateOptional("2026-11-20", today: today) == .ok("2026-11-20"))
        #expect(FundValidation.tradeDateOptional(" 2026-11-19 ", today: today) == .ok("2026-11-19"))
        #expect(FundValidation.tradeDateOptional("2026-11-21", today: today) == .fail("不能记到将来"))
        #expect(FundValidation.tradeDateOptional("2026-12-01", today: today) == .fail("不能记到将来"))
        #expect(FundValidation.tradeDateOptional("2026-2-03", today: today) == .fail("交易日期须为 YYYY-MM-DD"))
        #expect(FundValidation.tradeDateOptional("20261120", today: today) == .fail("交易日期须为 YYYY-MM-DD"))
        #expect(FundValidation.tradeDateOptional("2026/11/20", today: today) == .fail("交易日期须为 YYYY-MM-DD"))
        #expect(FundValidation.tradeDateOptional("２０２６-11-20", today: today) == .fail("交易日期须为 YYYY-MM-DD"))
        #expect(FundValidation.tradeDateOptional("2026-02-30", today: today) == .fail("交易日期不存在"))
        #expect(FundValidation.tradeDateOptional("2026-13-01", today: today) == .fail("交易日期不存在"))
        #expect(FundValidation.tradeDateOptional("2026-00-10", today: today) == .fail("交易日期不存在"))
        #expect(FundValidation.tradeDateOptional("2026-11-00", today: today) == .fail("交易日期不存在"))
        #expect(FundValidation.tradeDateOptional("2026-04-31", today: today) == .fail("交易日期不存在"))
    }

    @Test("闰年：能被 4 整除且不被 100 整除，或者被 400 整除")
    func leapDays() {
        #expect(FundValidation.tradeDateOptional("2024-02-29", today: "2026-11-20") == .ok("2024-02-29"))
        #expect(FundValidation.tradeDateOptional("2000-02-29", today: "2026-11-20") == .ok("2000-02-29"))
        #expect(FundValidation.tradeDateOptional("2025-02-29", today: "2026-11-20") == .fail("交易日期不存在"))
        #expect(FundValidation.tradeDateOptional("2100-02-29", today: "2200-01-01") == .fail("交易日期不存在"))
    }

    @Test("服务器没给「今天」时任何日期都是将来：不让人在没有基准的情况下记账")
    func noToday() {
        #expect(FundValidation.tradeDateOptional("2026-11-20", today: "") == .fail("不能记到将来"))
    }
}
