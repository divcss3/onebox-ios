import Foundation

/// KnockFailure 是敲门失败的三种样子，对应三种不同的处理：清掉口令、稍后再试、检查网络。
public enum KnockFailure: Error, Equatable, Sendable {
    /// rejected 是服务器不认这个口令：口令错了、换过了，或这个地址根本不是 OneBox。
    /// 服务器对这些失败都回同一个空 404，探测的人分不出，所以 App 也分不出。
    case rejected
    /// rateLimited 是这个来源敲门太频繁被限流了；`retryAfterSeconds` 是服务器说的等待秒数，没说就是 nil。
    case rateLimited(retryAfterSeconds: Int?)
    /// unreachable 是没敲成，但不是口令的错：没连上、超时、服务器出错，或回的不是 OneBox 的响应。附一句给用户看的话。
    case unreachable(String)

    /// message 是给用户看的话。
    public var message: String {
        switch self {
        case .rejected: AuthMessages.knockRejected
        case .rateLimited: Messages.tooManyRequests
        case .unreachable(let message): message
        }
    }
}

/// GateService 用口令向服务器换门禁令牌（`POST /api/gate/knock`）。
///
/// 它不走 `APIClient`：敲门是进信封、凭据这套规矩之前的事——请求不带任何凭据，成功的响应不套信封，
/// 失败只有一个空 404。传输、时限与日志仍用同样的零件，所以行为和别的请求一致。
public struct GateService: Sendable {
    static let path = "/api/gate/knock"

    private let server: ServerAddress
    private let transport: any HTTPTransport
    private let clock: any Clock<Duration>
    private let log: any RequestLog

    public init(
        server: ServerAddress, transport: any HTTPTransport, clock: any Clock<Duration> = ContinuousClock(),
        log: any RequestLog = OSRequestLog()
    ) {
        self.server = server
        self.transport = transport
        self.clock = clock
        self.log = log
    }

    /// knock 敲一次门。失败抛 `KnockFailure`；调用方取消抛 `CancellationError`。
    public func knock(secret: GateSecret) async throws -> GateToken {
        try Task.checkCancellation()
        let request = try makeRequest(secret: secret)
        let started = ContinuousClock.now
        var status: Int?
        defer {
            // 日志里只有方法、路径、状态码与耗时；口令在请求体里，不会进来。
            log.record(
                RequestLogEntry(
                    method: "POST", path: Self.path, status: status,
                    milliseconds: APIClient.milliseconds(since: started)
                ))
        }
        let data: Data
        let response: HTTPURLResponse
        do {
            let transport = transport
            (data, response) = try await withDeadline(clock: clock, Timeouts.request) {
                try await transport.data(for: request)
            }
        } catch {
            throw Self.failure(from: error)
        }
        status = response.statusCode
        return try Self.interpret(data, response)
    }

    private func makeRequest(secret: GateSecret) throws -> URLRequest {
        guard let url = server.endpoint(Self.path), let body = try? RequestBody.json(KnockBody(secret: secret.revealed))
        else { throw KnockFailure.unreachable(Messages.fallbackFailure) }
        var request = URLRequest(url: url)
        request.httpMethod = HTTPMethod.post.rawValue
        // 与 APIClient 一样：身份只靠请求头，不处理 Cookie、不走缓存。
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = Timeouts.request.timeInterval
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(body.contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = body.data
        return request
    }

    /// failure 把传输与竞速抛出的错误统一成敲门失败；调用方取消不算失败，仍是 `CancellationError`。
    private static func failure(from error: any Error) -> any Error {
        let translated = APIClient.translate(error)
        guard let apiError = translated as? ApiError else { return translated }
        return KnockFailure.unreachable(apiError.message)
    }

    private static func interpret(_ data: Data, _ response: HTTPURLResponse) throws -> GateToken {
        switch response.statusCode {
        case 200..<300:
            // 令牌自己带着到期时间，响应里的 expires_at 是重复的，不看。
            guard let body = try? JSONDecoder().decode(KnockResponse.self, from: data),
                let token = GateToken(body.gateToken)
            else { throw KnockFailure.unreachable(Messages.unrecognisedResponse) }
            return token
        case 404:
            throw KnockFailure.rejected
        case 429:
            throw KnockFailure.rateLimited(retryAfterSeconds: retryAfter(response))
        default:
            throw KnockFailure.unreachable(Messages.serviceUnavailable(status: response.statusCode))
        }
    }

    /// retryAfter 读响应头 `Retry-After` 里的秒数；服务器只会给整数秒，别的写法（日期）当作没给。
    private static func retryAfter(_ response: HTTPURLResponse) -> Int? {
        guard let text = response.value(forHTTPHeaderField: "Retry-After"),
            let seconds = Int(text.trimmingCharacters(in: .whitespaces)), seconds > 0
        else { return nil }
        return seconds
    }
}

private struct KnockBody: Encodable {
    let secret: String
}

private struct KnockResponse: Decodable {
    let gateToken: String

    private enum CodingKeys: String, CodingKey { case gateToken = "gate_token" }
}
