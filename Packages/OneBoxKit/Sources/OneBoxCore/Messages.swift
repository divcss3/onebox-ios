/// Messages 集中放面向用户的固定文案，逐字与 Web（`http.ts`、`stream.ts`、`errors.ts`）和后端（`httpx`、`auth`）一致，
/// 因为同一个失败在两个客户端里该说同一句话；`scripts/ios-contract.test.mjs` 守着一致，新增一条要同时登记它的来源。
public enum Messages {
    /// networkFailure 是根本没收到响应（离线、被拒绝、连接中断）时的话。
    public static let networkFailure = "网络连接失败，请检查网络后重试"
    /// requestTimeout 是请求超过时限时的话。
    public static let requestTimeout = "请求超时，请稍后重试"
    /// unrecognisedResponse 是服务器回了成功状态，但响应体不是约定的信封（或数据形状不对）时的话。
    public static let unrecognisedResponse = "服务器返回了无法识别的响应"
    /// streamBroken 是实时连接（SSE）断了或太久没有动静时的话。
    public static let streamBroken = "实时连接中断了"
    /// fallbackFailure 是不该把内部细节讲给用户时的兜底文案。
    public static let fallbackFailure = "出错了，请稍后重试"
    /// gateRefused 是所有"没登录"的 401 共用的话：门禁令牌缺失或过期、会话过期或被吊销，逐字相同。
    public static let gateRefused = "请先登录"
    /// wrongCode 是登录接口自己校验失败的那一句：码错、过期、用过、邮箱不在名单里都是它，外人探测不出名单。
    public static let wrongCode = "验证码不正确或已过期"

    /// tooManyRequests 是被限流（429）时的话，与后端 `ratelimit.TooManyMessage` 逐字一致。
    public static let tooManyRequests = "请求过于频繁，请稍后再试"

    /// serviceUnavailable 是响应不是信封、状态又是失败（比如代理的错误页）时的话。
    public static func serviceUnavailable(status: Int) -> String {
        "服务暂时不可用（HTTP \(status)）"
    }

    /// requestFailed 是失败的信封里没有写原因时的话。
    public static func requestFailed(status: Int) -> String {
        "请求失败（HTTP \(status)）"
    }
}
