import Foundation

/// FundValidation 是基金表单的校验，规则与文案逐条对应 Web 的 `validate.ts`：两个客户端对同一份输入说同一句话。
/// 服务器还会再校验一遍；这里先拦住，是为了让人在表单里就看到是哪一项不对，而不是等一次请求。
enum FundValidation {
    /// Checked 是一个可选项的校验结果：`error` 有值就是不合格；两个都是 nil 表示这一项留空了。
    struct Checked<Value: Equatable & Sendable>: Equatable, Sendable {
        var error: String?
        var value: Value?

        static var empty: Self { Self(error: nil, value: nil) }
        static func fail(_ message: String) -> Self { Self(error: message, value: nil) }
        static func ok(_ value: Value) -> Self { Self(error: nil, value: value) }
    }

    /// Parsed 是把一段文字读成数的结果。
    enum Parsed: Equatable, Sendable {
        case value(Double)
        case failure(String)
    }

    // MARK: 数

    /// parseDecimal 只接受十进制字面量：可带正负号，整数部分至少一位，有小数点则后面至少一位；拒绝科学计数法与空串。
    static func parseDecimal(_ input: String, label: String = FundManageMessages.valueLabel) -> Parsed {
        let text = trim(input)
        if text.isEmpty { return .failure(FundManageMessages.pleaseFill(label)) }
        guard isDecimalLiteral(text) else { return .failure(FundManageMessages.malformed(label)) }
        // 写法合格的数字串仍可能大到装不进 Double（几百位的整数）。
        guard let value = Double(text), value.isFinite else { return .failure(FundManageMessages.invalid(label)) }
        return .value(value)
    }

    /// hasAtMostTwoDecimals 按文字数小数位：金额最多两位，`1.005` 不行，`1.50` 可以。
    static func hasAtMostTwoDecimals(_ input: String) -> Bool {
        let text = trim(input)
        guard isDecimalLiteral(text) else { return false }
        guard let dot = text.firstIndex(of: ".") else { return true }
        return text.distance(from: text.index(after: dot), to: text.endIndex) <= 2
    }

    // MARK: 添加基金

    /// fundCode 返回错误；合格返回 nil。
    static func fundCode(_ input: String) -> String? {
        let scalars = trim(input).unicodeScalars
        return scalars.count == 6 && scalars.allSatisfy(isDigit) ? nil : FundManageMessages.codeInvalid
    }

    /// nameOptional 在留空时合格（服务器按代码去查名称）。长度按 UTF-16 单元数，与 Web 的 `String.length` 一致。
    static func nameOptional(_ input: String) -> String? {
        let text = trim(input)
        if text.isEmpty { return nil }
        return (1...60).contains(text.utf16.count) ? nil : FundManageMessages.nameInvalid
    }

    static func nameRequired(_ input: String) -> String? {
        (1...60).contains(trim(input).utf16.count) ? nil : FundManageMessages.nameInvalid
    }

    static func sharesOptional(_ input: String) -> Checked<Double> {
        switch parseOptional(input, label: FundManageMessages.sharesLabel) {
        case .some(.failure(let message)): return .fail(message)
        case .none: return .empty
        case .some(.value(let value)):
            return value < 0 || value > 1e9 ? .fail(FundManageMessages.sharesRange) : .ok(value)
        }
    }

    static func holdingReturnOptional(_ input: String) -> Checked<Double> {
        switch parseOptional(input, label: FundManageMessages.holdingLabel) {
        case .some(.failure(let message)): return .fail(message)
        case .none: return .empty
        case .some(.value(let value)):
            return abs(value) > 1e9 ? .fail(FundManageMessages.holdingRange) : .ok(value)
        }
    }

    /// addFundHoldingPair 检查份额与持有收益是否自洽：没有份额就谈不上持有收益。留空按 0 算。
    static func addFundHoldingPair(shares: Double?, holding: Double?) -> String? {
        (shares ?? 0) == 0 && (holding ?? 0) != 0 ? FundManageMessages.holdingPairInvalid : nil
    }

    // MARK: 定投

    static func dcaOptional(_ input: String) -> Checked<Double> {
        switch parseOptional(input, label: FundManageMessages.dcaFieldLabel) {
        case .some(.failure(let message)): return .fail(message)
        case .none: return .empty
        case .some(.value(let value)): return checkDca(input, value)
        }
    }

    static func dcaRequired(_ input: String) -> Checked<Double> {
        switch parseDecimal(input, label: FundManageMessages.dcaRequiredLabel) {
        case .failure(let message): .fail(message)
        case .value(let value): checkDca(input, value)
        }
    }

    // MARK: 校准

    /// CalibrateChecked 是校准表单的校验结果：份额与持有收益各有各的错误位置。
    struct CalibrateChecked: Equatable, Sendable {
        var sharesError: String?
        var holdingError: String?
        var shares: Double?
        var holding: Double?
    }

    /// calibrate 先看份额再看持有收益，份额有错就不再往下看（与 Web 一致：同一时刻只指出一处）。
    static func calibrate(shares: String, holding: String) -> CalibrateChecked {
        let parsedShares: Double
        switch parseDecimal(shares, label: FundManageMessages.sharesLabel) {
        case .failure(let message): return CalibrateChecked(sharesError: message)
        case .value(let value): parsedShares = value
        }
        if parsedShares < 0 || parsedShares > 1e9 {
            return CalibrateChecked(sharesError: FundManageMessages.sharesRange)
        }
        let parsedHolding: Double
        switch parseDecimal(holding, label: FundManageMessages.holdingLabel) {
        case .failure(let message): return CalibrateChecked(holdingError: message)
        case .value(let value): parsedHolding = value
        }
        if abs(parsedHolding) > 1e9 { return CalibrateChecked(holdingError: FundManageMessages.holdingRange) }
        if parsedShares == 0, parsedHolding != 0 {
            return CalibrateChecked(holdingError: FundManageMessages.calibratePairInvalid)
        }
        return CalibrateChecked(shares: parsedShares, holding: parsedHolding)
    }

    // MARK: 买入与卖出

    static func buyAmount(_ input: String) -> Checked<Double> {
        switch parseDecimal(input, label: FundManageMessages.buyFieldLabel) {
        case .failure(let message): return .fail(message)
        case .value(let value):
            if !hasAtMostTwoDecimals(input) { return .fail(FundManageMessages.amountDecimals) }
            return value <= 0 || value > 1e8 ? .fail(FundManageMessages.buyRange) : .ok(value)
        }
    }

    static func sellShares(_ input: String) -> Checked<Double> {
        switch parseDecimal(input, label: FundManageMessages.sellSharesLabel) {
        case .failure(let message): .fail(message)
        case .value(let value): value <= 0 || value > 1e9 ? .fail(FundManageMessages.sellRange) : .ok(value)
        }
    }

    /// tradeDateOptional 要求严格的 `YYYY-MM-DD`、在日历上存在、不晚于服务器的「今天」。留空表示由服务器按此刻定。
    /// 日期的先后直接比字符串：同样的位数、全是数字，字典序就是时间序。
    static func tradeDateOptional(_ input: String, today: String) -> Checked<String> {
        let text = trim(input)
        if text.isEmpty { return .empty }
        guard let parts = FundDates.strictParts(text) else { return .fail(FundManageMessages.dateFormat) }
        if parts.month < 1 || parts.month > 12 || parts.day < 1
            || parts.day > FundDates.daysInMonth(parts.year, parts.month)
        {
            return .fail(FundManageMessages.dateMissing)
        }
        if text > today { return .fail(FundManageMessages.dateFuture) }
        return .ok(text)
    }

    // MARK: 内部

    private static func checkDca(_ input: String, _ value: Double) -> Checked<Double> {
        if !hasAtMostTwoDecimals(input) { return .fail(FundManageMessages.dcaDecimals) }
        return value < 0 || value > 100_000 ? .fail(FundManageMessages.dcaRange) : .ok(value)
    }

    /// parseOptional 留空返回 nil，其余同 `parseDecimal`。
    private static func parseOptional(_ input: String, label: String) -> Parsed? {
        trim(input).isEmpty ? nil : parseDecimal(input, label: label)
    }

    private static func trim(_ input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x30 && scalar.value <= 0x39
    }

    /// isDecimalLiteral 即 Web 的 `/^[+-]?\d+(?:\.\d+)?$/`：`\d` 只认半角数字，所以全角数字、阿拉伯数字不算。
    private static func isDecimalLiteral(_ text: String) -> Bool {
        var scalars = Array(text.unicodeScalars)[...]
        if let first = scalars.first, first == "+" || first == "-" { scalars = scalars.dropFirst() }
        let whole = scalars.prefix(while: isDigit)
        guard !whole.isEmpty else { return false }
        scalars = scalars.dropFirst(whole.count)
        if scalars.isEmpty { return true }
        guard scalars.first == "." else { return false }
        scalars = scalars.dropFirst()
        return !scalars.isEmpty && scalars.allSatisfy(isDigit)
    }
}
