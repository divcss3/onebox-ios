import Foundation

/// HTTPMethod 是 API 用到的几种方法。
public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

/// APIClient 是 App 里所有 API 调用的唯一出口，行为逐条对应 Web 的 `api/http.ts`：
/// 请求带上当时的门禁令牌与会话令牌；响应拆开信封，成功交出 data，失败一律抛 `ApiError`；
/// 有总时限；调用方取消不算失败；门禁令牌被服务器续期时存下新的。
///
/// 它自己从不弹提示：读失败写在界面里，写失败由调用方决定怎么说（`describeError`）。
/// 依赖（传输、凭据来源、时钟、日志、未授权处理器）全部从外面注入，所以能整个替换成替身来测。
public final class APIClient: Sendable {
    /// UnauthorizedHandler 在服务器回「请先登录」的 401 时被调用：门禁令牌或会话失效了，该由认证流程重新判定。
    /// 并发的多个 401 只处理一次是处理器自己的事（认证状态机单飞），这里每个 401 都调一次。
    public typealias UnauthorizedHandler = @Sendable () async -> Void

    /// apiBase 是所有接口共同的路径前缀；调用方给的路径都相对它。
    static let apiBase = "/api"
    static let gateTokenHeader = "X-Gate-Token"
    static let renewedGateTokenHeader = "X-Gate-Token-Renewed"

    let transport: any HTTPTransport
    let credentials: any CredentialSource
    let clock: any Clock<Duration>
    let log: any RequestLog
    private let baseURL: URL
    private let onUnauthorized: UnauthorizedHandler?

    /// init 的 `baseURL` 只取其中的协议、主机与端口（形如 `https://box.example.test` 或 `http://192.0.2.7:18080`），
    /// 所有请求都落在它的 `/api` 之下。
    public init(
        baseURL: URL,
        transport: any HTTPTransport,
        credentials: any CredentialSource,
        clock: any Clock<Duration> = ContinuousClock(),
        log: any RequestLog = OSRequestLog(),
        onUnauthorized: UnauthorizedHandler? = nil
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.credentials = credentials
        self.clock = clock
        self.log = log
        self.onUnauthorized = onUnauthorized
    }

    // MARK: 取数据与写数据

    /// get 读一个接口，把信封里的 data 解码成 `Value`。`path` 以 `/` 开头，不含查询串（查询参数走 `query`）；
    /// 路径里用户给的名字要先用 `URLEncoding.encode` 编码。
    public func get<Value: Decodable & Sendable>(
        _ path: String, query: [URLQueryItem] = [], options: RequestOptions = RequestOptions()
    ) async throws -> Value {
        try await request(.get, path, query: query, body: .none, options: options)
    }

    public func post<Value: Decodable & Sendable>(
        _ path: String, body: RequestBody = .none, options: RequestOptions = RequestOptions()
    ) async throws -> Value {
        try await request(.post, path, query: [], body: body, options: options)
    }

    /// postUpload 用磁盘上的请求体文件上传（multipart 已写好），不把大文件读进内存；`progress` 在 0…1。
    public func postUpload<Value: Decodable & Sendable>(
        _ path: String, bodyFile: URL, contentType: String, options: RequestOptions = .upload,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> Value {
        let (data, response) = try await exchangeUpload(
            .post, path, bodyFile: bodyFile, contentType: contentType, options: options, progress: progress)
        do {
            return try unwrap(Value.self, data: data, response: response)
        } catch let error as ApiError {
            throw await reported(error, skipUnauthorizedHandler: options.skipUnauthorizedHandler)
        }
    }

    public func put<Value: Decodable & Sendable>(
        _ path: String, body: RequestBody = .none, options: RequestOptions = RequestOptions()
    ) async throws -> Value {
        try await request(.put, path, query: [], body: body, options: options)
    }

    public func delete<Value: Decodable & Sendable>(
        _ path: String, query: [URLQueryItem] = [], options: RequestOptions = RequestOptions()
    ) async throws -> Value {
        try await request(.delete, path, query: query, body: .none, options: options)
    }

    /// post 做一件事，不关心响应里的 data。
    public func post(
        _ path: String, body: RequestBody = .none, options: RequestOptions = RequestOptions()
    ) async throws {
        let _: Empty = try await request(.post, path, query: [], body: body, options: options)
    }

    public func put(
        _ path: String, body: RequestBody = .none, options: RequestOptions = RequestOptions()
    ) async throws {
        let _: Empty = try await request(.put, path, query: [], body: body, options: options)
    }

    public func delete(
        _ path: String, query: [URLQueryItem] = [], options: RequestOptions = RequestOptions()
    ) async throws {
        let _: Empty = try await request(.delete, path, query: query, body: .none, options: options)
    }

    /// download 带着凭据取二进制（图片、文件），不要求 JSON；失败时读出服务器信封里的话，与别的调用一致。
    public func download(
        _ path: String, query: [URLQueryItem] = [], options: RequestOptions = RequestOptions()
    ) async throws -> Data {
        let (data, response) = try await exchange(
            .get, path, query: query, body: .none, accept: "*/*", timeout: options.timeout ?? Timeouts.request,
            prefix: options.prefix)
        guard (200..<300).contains(response.statusCode) else {
            throw await reported(
                failure(from: data, response: response), skipUnauthorizedHandler: options.skipUnauthorizedHandler)
        }
        return data
    }

    /// streamDownload 带着凭据发一个 GET，响应头一到就返回，响应体按块陆续送来：大文件分段读取（边下边播）用，
    /// Range 等额外请求头由调用方给。非 2xx 时读完错误信封抛 `ApiError`，与别的调用一致；
    /// 调用方不再读（任务取消或跳出循环）时连接随之放弃。时限只管到响应头到达，响应体流多久不受它限制。
    public func streamDownload(
        _ path: String, query: [URLQueryItem] = [], headers: [String: String] = [:],
        options: RequestOptions = RequestOptions()
    ) async throws -> HTTPStreamResponse {
        try Task.checkCancellation()
        var request = try await makeRequest(
            .get, path, query: query, body: .none, accept: "*/*", timeout: options.timeout ?? Timeouts.request,
            prefix: options.prefix)
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let streamRequest = request
        let started = ContinuousClock.now
        var status: Int?
        defer {
            log.record(
                RequestLogEntry(
                    method: "GET", path: options.prefix + path, status: status,
                    milliseconds: Self.milliseconds(since: started)))
        }
        do {
            let transport = transport
            let timeout = options.timeout ?? Timeouts.request
            let head = try await withDeadline(clock: clock, timeout) {
                try await transport.stream(for: streamRequest)
            }
            status = head.response.statusCode
            await noteRenewedGateToken(in: head.response)
            guard (200..<300).contains(head.response.statusCode) else {
                let body = try await Self.readFailureBody(head.chunks)
                throw await reported(
                    failure(from: body, response: head.response),
                    skipUnauthorizedHandler: options.skipUnauthorizedHandler)
            }
            return head
        } catch {
            throw Self.translate(error)
        }
    }

    /// readFailureBody 读一段有限的错误信封（最多 64 KB）；再大就不是信封了，不跟着读下去。
    private static func readFailureBody(_ chunks: AsyncThrowingStream<Data, any Error>) async throws -> Data {
        var data = Data()
        for try await chunk in chunks {
            data.append(chunk)
            if data.count >= 64_000 { break }
        }
        return data
    }

    // MARK: 一次请求

    private func exchangeUpload(
        _ method: HTTPMethod, _ path: String, bodyFile: URL, contentType: String, options: RequestOptions,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        var request = try await makeRequest(
            method, path, query: [], body: .none, accept: "application/json",
            timeout: options.timeout ?? Timeouts.upload, prefix: options.prefix)
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let uploadRequest = request
        let started = ContinuousClock.now
        var status: Int?
        defer {
            log.record(
                RequestLogEntry(
                    method: method.rawValue, path: (options.prefix) + path, status: status,
                    milliseconds: Self.milliseconds(since: started)))
        }
        do {
            let transport = transport
            let timeout = options.timeout ?? Timeouts.upload
            let (data, response) = try await withDeadline(clock: clock, timeout) {
                try await transport.upload(for: uploadRequest, fromFile: bodyFile, progress: progress)
            }
            status = response.statusCode
            await noteRenewedGateToken(in: response)
            return (data, response)
        } catch {
            throw Self.translate(error)
        }
    }

    private func request<Value: Decodable & Sendable>(
        _ method: HTTPMethod, _ path: String, query: [URLQueryItem], body: RequestBody, options: RequestOptions
    ) async throws -> Value {
        let (data, response) = try await exchange(
            method, path, query: query, body: body, accept: "application/json",
            timeout: options.timeout ?? Timeouts.request, prefix: options.prefix)
        do {
            return try unwrap(Value.self, data: data, response: response)
        } catch let error as ApiError {
            throw await reported(error, skipUnauthorizedHandler: options.skipUnauthorizedHandler)
        }
    }

    /// exchange 发出请求并拿到响应，不管响应是成功还是失败：构造请求、总时限、传输错误翻译、门禁令牌续期、日志。
    private func exchange(
        _ method: HTTPMethod, _ path: String, query: [URLQueryItem], body: RequestBody, accept: String,
        timeout: Duration, prefix: String
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        let request = try await makeRequest(
            method, path, query: query, body: body, accept: accept, timeout: timeout, prefix: prefix)
        let started = ContinuousClock.now
        var status: Int?
        defer {
            log.record(
                RequestLogEntry(
                    method: method.rawValue, path: prefix + path, status: status,
                    milliseconds: Self.milliseconds(since: started)))
        }
        do {
            let transport = transport
            let (data, response) = try await withDeadline(clock: clock, timeout) {
                try await transport.data(for: request)
            }
            status = response.statusCode
            await noteRenewedGateToken(in: response)
            return (data, response)
        } catch {
            throw Self.translate(error)
        }
    }

    // MARK: 请求的构造

    /// makeRequest 拼出带齐请求头的 `URLRequest`；每次现读凭据，令牌更换后下一个请求立即生效。
    func makeRequest(
        _ method: HTTPMethod, _ path: String, query: [URLQueryItem], body: RequestBody, accept: String,
        timeout: Duration, prefix: String = APIClient.apiBase
    ) async throws -> URLRequest {
        var request = URLRequest(url: try makeURL(path: path, query: query, prefix: prefix))
        request.httpMethod = method.rawValue
        // 身份只靠请求头；不处理 Cookie、不走缓存，响应每次都取最新的。
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = timeout.timeInterval
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let gate = await credentials.gateToken() {
            request.setValue(gate, forHTTPHeaderField: Self.gateTokenHeader)
        }
        if let session = await credentials.sessionToken() {
            request.setValue("Bearer \(session)", forHTTPHeaderField: "Authorization")
        }
        if let data = body.data {
            request.httpBody = data
            if let contentType = body.contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        }
        return request
    }

    private func makeURL(path: String, query: [URLQueryItem], prefix: String) throws -> URL {
        // 路径写错是编程错误，不是服务器的问题；报成兜底文案，别让一个空请求发出去。
        let invalid = ApiError(status: 0, message: Messages.fallbackFailure)
        guard path.hasPrefix("/"), !path.contains("?"), !path.contains("#"),
            var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        else { throw invalid }
        components.percentEncodedPath = prefix + path
        if !query.isEmpty {
            components.percentEncodedQuery = query.map { item in
                let name = URLEncoding.encode(item.name)
                return item.value.map { "\(name)=\(URLEncoding.encode($0))" } ?? name
            }.joined(separator: "&")
        }
        guard let url = components.url else { throw invalid }
        return url
    }

    // MARK: 响应的处理

    /// unwrap 拆开信封：HTTP 2xx 且 `code == 0` 才是成功，交出 data；其余都是失败。
    private func unwrap<Value: Decodable>(_ type: Value.Type, data: Data, response: HTTPURLResponse) throws -> Value {
        let decoder = JSONDecoder()
        guard (200..<300).contains(response.statusCode), let head = try? decoder.decode(EnvelopeHead.self, from: data),
            head.code == 0
        else { throw failure(from: data, response: response) }
        do {
            return try decoder.decode(EnvelopeData<Value>.self, from: data).data
        } catch {
            // 信封没问题但 data 的形状对不上要的类型：对用户只说无法识别，解码细节只会吓到人。
            throw ApiError(status: response.statusCode, code: head.code, message: Messages.unrecognisedResponse)
        }
    }

    /// failure 把一个失败的响应读成 `ApiError`：服务器信封里的话优先，不是信封（比如代理的错误页）就按状态码说。
    func failure(from data: Data, response: HTTPURLResponse) -> ApiError {
        let status = response.statusCode
        let decoder = JSONDecoder()
        guard let head = try? decoder.decode(EnvelopeHead.self, from: data) else {
            let message =
                (200..<300).contains(status)
                ? Messages.unrecognisedResponse : Messages.serviceUnavailable(status: status)
            return ApiError(status: status, message: message)
        }
        return ApiError(
            status: status, code: head.code,
            message: head.message.isEmpty ? Messages.requestFailed(status: status) : head.message,
            data: (try? decoder.decode(EnvelopeFailureData.self, from: data))?.data)
    }

    /// reported 在需要时通知未授权处理器，然后原样返回错误让调用方抛出。
    /// 只有「请先登录」的 401 才触发：登录接口自己校验失败的 401 是另一句话，不是「没登录」。
    func reported(_ error: ApiError, skipUnauthorizedHandler: Bool) async -> ApiError {
        if error.status == 401, error.message == Messages.gateRefused, !skipUnauthorizedHandler {
            await onUnauthorized?()
        }
        return error
    }

    /// noteRenewedGateToken 存下服务器在响应头里给的新门禁令牌；成功与失败的响应上都可能带。
    func noteRenewedGateToken(in response: HTTPURLResponse) async {
        guard let renewed = response.value(forHTTPHeaderField: Self.renewedGateTokenHeader), !renewed.isEmpty else {
            return
        }
        await credentials.store(renewedGateToken: renewed)
    }

    /// translate 把传输层与竞速抛出的各种错误统一成 `ApiError`；调用方取消不算失败，仍然是 `CancellationError`。
    static func translate(_ error: any Error) -> any Error {
        if Task.isCancelled || error is CancellationError { return CancellationError() }
        if let apiError = error as? ApiError { return apiError }
        if (error as? URLError)?.code == .timedOut { return ApiError(status: 0, message: Messages.requestTimeout) }
        if (error as? URLError)?.code == .appTransportSecurityRequiresSecureConnection {
            return ApiError(status: 0, message: AuthMessages.insecureConnection)
        }
        // 其余一律说网络失败，不把系统错误的细节讲给用户。
        return ApiError(status: 0, message: Messages.networkFailure)
    }

    static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let parts = start.duration(to: .now).components
        return Int(parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000)
    }
}

extension Duration {
    /// timeInterval 是以秒为单位的小数，`URLRequest.timeoutInterval` 要这种形式。
    var timeInterval: TimeInterval {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
