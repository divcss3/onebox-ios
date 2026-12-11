import Foundation

/// LoginRules 是登录界面用的规则与文案，逐字沿用 Web 的 `LoginView.vue`；`scripts/ios-contract.test.mjs` 守着一致。
/// 它们是纯数据与纯函数，界面（`LoginView`）只负责把它们画出来。
public enum LoginRules {
    /// codeLength 是验证码的位数，与后端 `auth` 包一致，这里只用来限制输入、写提示。
    public static let codeLength = 6
    /// codeValidMinutes 是验证码的有效分钟数。
    public static let codeValidMinutes = 5

    public static let emailRequired = "请输入邮箱地址"
    public static let codeRequired = "请输入验证码"
    public static let sendFailed = "发送失败，请稍后重试"
    public static let signInFailed = "登录失败，请稍后重试"
    /// codeSentHint 在要过验证码之后显示。话里不说邮箱在不在名单里：服务器对任何格式正确的邮箱都回同一句，外人探测不出名单。
    public static let codeSentHint = "若这个邮箱有权访问，验证码已发出，\(codeValidMinutes) 分钟内有效。"

    /// sendCodeLabel 是还没要过验证码时按钮上的字。
    public static let sendCodeLabel = "发送验证码"
    /// resendLabel 是要过之后、冷却结束时按钮上的字。
    public static let resendLabel = "重新发送"
    /// waitLabel 是冷却中按钮上的字。
    public static func waitLabel(seconds: Int) -> String {
        "\(seconds) 秒后重发"
    }

    /// normalizedCode 只留 ASCII 数字、最多 `codeLength` 位：粘贴时带进来的空格、横线、字母顺手去掉。
    /// 只认 `0-9`（与网页的 `\D` 一致），全角数字与别的文字里的数字都不算。
    public static func normalizedCode(_ raw: String) -> String {
        let digits = raw.unicodeScalars.filter { $0.value >= 0x30 && $0.value <= 0x39 }
        return String(String.UnicodeScalarView(digits.prefix(codeLength)))
    }

    /// addressKey 是邮箱的比较键：去首尾空白、转小写。冷却按它分别计，换个写法不算另一个邮箱。
    public static func addressKey(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// CodeCooldown 记着每个邮箱要过验证码之后还要等多久才能再要。
///
/// 冷却按邮箱分别计（服务器也是这样，换一个邮箱不必等），按截止时刻算而不是数了几次：
/// 界面在后台时计时器会被系统放慢，截止时刻不受影响。时间由调用方传入，所以能脱离界面单测。
public struct CodeCooldown: Sendable, Equatable {
    private struct Entry: Sendable, Equatable {
        let deadline: Date
        /// length 是当初的冷却时长：系统时钟被往回拨时，剩余不该超过它。
        let length: TimeInterval
    }

    private var entries: [String: Entry] = [:]

    public init() {}

    /// record 记下这个邮箱刚要过验证码，服务器说 `seconds` 秒之后才能再要。
    public mutating func record(email: String, seconds: Int, at now: Date) {
        let length = TimeInterval(max(0, seconds))
        entries[LoginRules.addressKey(email)] = Entry(deadline: now.addingTimeInterval(length), length: length)
    }

    /// asked 表示这个邮箱要过验证码；之后冷却过了也一直是真，按钮写「重新发送」。
    public func asked(for email: String) -> Bool {
        entries[LoginRules.addressKey(email)] != nil
    }

    /// remaining 是还要等几秒，向上取整：还差零点几秒也算一秒，数到 0 才放开。
    public func remaining(for email: String, at now: Date) -> Int {
        guard let entry = entries[LoginRules.addressKey(email)] else { return 0 }
        let left = min(entry.deadline.timeIntervalSince(now), entry.length)
        return max(0, Int(left.rounded(.up)))
    }

    /// isWaiting 表示现在还不能再要。
    public func isWaiting(for email: String, at now: Date) -> Bool {
        remaining(for: email, at: now) > 0
    }

    /// sendLabel 是「发送验证码」按钮上的字。
    public func sendLabel(for email: String, at now: Date) -> String {
        let seconds = remaining(for: email, at: now)
        if seconds > 0 { return LoginRules.waitLabel(seconds: seconds) }
        return asked(for: email) ? LoginRules.resendLabel : LoginRules.sendCodeLabel
    }

    /// hint 是验证码输入框下面的提示，只有要过之后才有。
    public func hint(for email: String) -> String? {
        asked(for: email) ? LoginRules.codeSentHint : nil
    }
}
