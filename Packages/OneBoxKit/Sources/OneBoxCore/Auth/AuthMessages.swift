/// AuthMessages 是认证流程里只有 App 才有的提示文案（Web 没有「敲门链接」这回事），不进 `ios-contract` 的逐字比对。
/// 与 Web、后端共用的话在 `Messages` 与 `LoginRules`。
public enum AuthMessages {
    /// knockRejected 是服务器不认口令时的话。服务器对「口令错、口令换过、地址不是 OneBox」都回同一个空 404，所以三种可能都要提。
    public static let knockRejected = "口令不对或已更换，请重新粘贴最新的敲门链接"
    /// knockThrottled 是静默敲门被节流时的话：服务器每个来源 10 分钟只许敲 20 次，不能一失败就连着敲。
    public static let knockThrottled = "刚刚才试过连接，请稍等片刻再重试"
    /// credentialsNotSaved 是钥匙串写不进去时的话：口令保存不了，下次启动就连不上了，所以不往下走。
    public static let credentialsNotSaved = "无法把口令保存到钥匙串，请重试"
    /// gateTokenRefusedAgain 是刚换到的新门禁令牌还是被拒绝时的话：通常是手机的时间不准，或服务器正在维护。
    public static let gateTokenRefusedAgain = "服务器没有接受新的门禁令牌，请检查手机的日期与时间后重试"
    /// insecureConnection 是系统不许明文 http 连接（App Transport Security）时的话：公网地址只能用 https，家里内网口靠本地网络例外放行。
    public static let insecureConnection = "连不上：只有 https 域名或内网地址可以连接"
    /// gateRenewed 是登录途中门禁令牌失效、已经自动重新建立之后的话：这一次请求白费了，请用户再来一次。
    public static let gateRenewed = "与服务器的连接刚刚过期，已自动重新建立，请再试一次"
}
