/// Timeouts 是各类请求的时限，口径与 Web 的 `constants.ts` 一致。
public enum Timeouts {
    /// request 是普通请求从发出到收完响应的总时限。
    public static let request: Duration = .seconds(30)
    /// streamIdle 是事件流多久没有任何字节就当作断线；要比服务器发心跳的间隔（15 秒）长。
    public static let streamIdle: Duration = .seconds(45)
    /// upload 是上传大文件的总时限。
    public static let upload: Duration = .seconds(600)
    /// maxUploadBytes 是单个上传文件的大小上限（字节）。
    public static let maxUploadBytes = 100_000_000
    /// maxEditBytes 是可以在线编辑的文本上限（字节）。
    public static let maxEditBytes = 5_000_000
}

/// RequestOptions 是单次请求的可选项。
public struct RequestOptions: Sendable, Equatable {
    /// timeout 是这次请求的总时限；nil 用 `Timeouts.request`。
    public var timeout: Duration?
    /// skipUnauthorizedHandler 为真时，401 不触发"未授权处理器"，只作为普通错误抛出。
    /// 认证自己的接口（`me`、登录、退出）要设它：它们的 401 由认证流程自己处理，不能再回头触发一遍。
    public var skipUnauthorizedHandler: Bool
    /// outsideAPI 为真时路径相对服务器根而不是 `/api`：只有健康检查 `/healthz` 在 `/api` 之外。
    public var outsideAPI: Bool

    public init(timeout: Duration? = nil, skipUnauthorizedHandler: Bool = false, outsideAPI: Bool = false) {
        self.timeout = timeout
        self.skipUnauthorizedHandler = skipUnauthorizedHandler
        self.outsideAPI = outsideAPI
    }

    /// upload 是上传用的选项：时限放宽到 `Timeouts.upload`。
    public static let upload = RequestOptions(timeout: Timeouts.upload)

    /// prefix 是这次请求的路径前缀。
    var prefix: String { outsideAPI ? "" : APIClient.apiBase }
}

/// StreamOptions 是事件流的可选项。
public struct StreamOptions: Sendable, Equatable {
    /// idleTimeout 是多久没有任何字节（心跳也算）就当作断线。
    public var idleTimeout: Duration
    /// skipUnauthorizedHandler 为真时，服务器回 401 不触发"未授权处理器"。
    /// 页脚读数这类后台小部件用它：会话过期不该让用户正在填的页面突然跳走，留给用户的下一个操作去发现。
    public var skipUnauthorizedHandler: Bool

    public init(idleTimeout: Duration = Timeouts.streamIdle, skipUnauthorizedHandler: Bool = false) {
        self.idleTimeout = idleTimeout
        self.skipUnauthorizedHandler = skipUnauthorizedHandler
    }
}
