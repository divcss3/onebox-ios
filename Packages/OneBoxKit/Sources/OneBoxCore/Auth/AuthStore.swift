import Foundation
import Observation

/// KnockReason 是停在连接界面的原因，界面据此决定要不要提示。
public enum KnockReason: Sendable, Equatable {
    /// initial 是还没连过，或者没有口令可用来换令牌：界面不提示什么，只请用户粘贴敲门链接。
    case initial
    /// rejected 是服务器不认已存的口令：口令换过了。界面提示「口令不对或已更换」。
    case rejected
}

/// AuthPhase 是认证流程当前在哪一步，App 的根视图只看它决定显示什么。
public enum AuthPhase: Sendable, Equatable {
    /// launching 是启动中：正在读钥匙串、问服务器我是谁。
    case launching
    /// needsKnock 是需要连接（粘贴敲门链接）。
    case needsKnock(KnockReason)
    /// needsLogin 是门禁通过了，但还没登录：去输入邮箱与验证码。
    case needsLogin
    /// ready 是已登录，可以用应用了。
    case ready(Identity)
    /// unreachable 是连不上或没有定论：网络、超时、限流、服务器出错。凭据一概不动，用户可以重试。
    case unreachable(String)

    /// name 是写进日志的状态名，不带状态里的内容。
    var name: PhaseName {
        switch self {
        case .launching: .launching
        case .needsKnock: .needsKnock
        case .needsLogin: .needsLogin
        case .ready: .ready
        case .unreachable: .unreachable
        }
    }
}

/// AuthStore 是认证的状态机，也是 App 里「现在连着哪台服务器、登录的是谁」的唯一来源。
///
/// 它把几件事串在一起：钥匙串里的凭据（`CredentialVault`）、敲门（`GateService`）、`me` 与登录（`AuthService`）、
/// 请求用的令牌（`LiveCredentials`），并给界面一个 `phase`。规则见 `docs/ios.md` 的「认证与敲门」一节，要点：
/// - 门禁令牌缺失或不足 60 秒，先用口令静默敲门；服务器说 404 就立刻清掉口令，别的失败不动任何凭据。
/// - 静默敲门单飞、至少隔 30 秒（服务器每个来源 10 分钟只许敲 20 次）；用户自己点的重试与连接不受这个限制。
/// - 运行中任何接口回「请先登录」的 401，单飞地重新判定：`me` 说没登录是会话失效，`me` 也 401 或连不上是门禁令牌失效。
///   重新判定没有定论（断网、限流）时保持已登录，不把整个界面换成错误页。
/// - 凭据与服务器地址一旦被忘记或替换，仍在飞的旧请求回来也不许改状态（`epoch`）。
@MainActor
@Observable
public final class AuthStore {
    // MARK: 界面读的状态

    public private(set) var phase: AuthPhase = .launching
    /// server 是现在连着的服务器；界面只显示它的主机名。
    public private(set) var server: ServerAddress?
    /// cooldown 是各邮箱要验证码之后的冷却，界面按它画「N 秒后重发」。
    public private(set) var cooldown = CodeCooldown()
    /// api 是连着当前服务器、带着令牌的请求出口；没有服务器时是 nil。服务器换了会换成新的。
    public private(set) var api: APIClient?

    /// identity 是已登录的人；没登录（任何非 ready 的状态）是 nil。
    public var identity: Identity? {
        if case .ready(let identity) = phase { identity } else { nil }
    }

    /// canUse 判断登录的人能不能用某个应用；没登录一律不能。
    public func canUse(_ id: String, superOnly: Bool = false) -> Bool {
        identity?.canUse(id, superOnly: superOnly) ?? false
    }

    /// entry 是登录后该进哪个应用；没登录是 nil。
    public func entry(in tools: [ToolMeta]) -> ToolMeta? {
        identity?.entry(in: tools)
    }

    // MARK: 依赖与内部状态

    /// minKnockInterval 是两次静默敲门之间至少隔多少秒。
    private static let minKnockInterval: TimeInterval = 30
    /// renewalMargin 是门禁令牌剩余不足多少秒就换新的。
    private static let renewalMargin: TimeInterval = 60

    private let vault: CredentialVault
    private let credentials: LiveCredentials
    private let transport: any HTTPTransport
    private let clock: any Clock<Duration>
    private let now: @Sendable () -> Date
    private let log: any AuthLog
    private let requestLog: any RequestLog

    @ObservationIgnored private var lastSilentKnock: Date?
    @ObservationIgnored private var silentKnockTask: Task<KnockOutcome, Never>?
    @ObservationIgnored private var rejudgeTask: Task<Void, Never>?
    @ObservationIgnored private var isConnecting = false
    /// epoch 在忘记服务器、换服务器、重新启动时加一：一件事开始时记下它，回来发现变了，说明这件事已经过时，丢弃结果。
    @ObservationIgnored private var epoch = 0

    /// init 里的 `now` 是墙上时间（令牌到期、冷却、节流都看它），`clock` 只管请求的超时；测试各换各的。
    public init(
        vault: CredentialVault,
        transport: any HTTPTransport,
        clock: any Clock<Duration> = ContinuousClock(),
        now: @escaping @Sendable () -> Date = { Date() },
        log: any AuthLog = OSAuthLog(),
        requestLog: any RequestLog = OSRequestLog()
    ) {
        self.vault = vault
        self.credentials = LiveCredentials(vault: vault, log: log)
        self.transport = transport
        self.clock = clock
        self.now = now
        self.log = log
        self.requestLog = requestLog
    }

    // MARK: 启动与重试

    /// start 走启动流程：读钥匙串，必要时静默敲门，再问服务器我是谁，落到某个 `phase`。
    /// 可以重复调用，每次都从头来。
    public func start() async {
        epoch += 1
        let epoch = epoch
        setPhase(.launching)
        let snapshot = vault.load()
        credentials.load(snapshot)
        log.record(
            .started(
                server: snapshot.server != nil, secret: snapshot.secret != nil, gateToken: snapshot.gateToken != nil,
                session: snapshot.sessionToken != nil))
        if snapshot.failedReads > 0 { log.record(.vaultReadFailed(count: snapshot.failedReads)) }
        install(server: snapshot.server)
        guard snapshot.server != nil, snapshot.secret != nil || snapshot.gateToken != nil else {
            setPhase(.needsKnock(.initial))
            return
        }
        apply(await resolveIdentity(userInitiated: false), epoch: epoch, wasReady: false)
    }

    /// retry 是「连不上」界面上的重试；用户自己点的，所以不受静默敲门的节流。其他状态下什么也不做。
    public func retry() async {
        guard case .unreachable = phase else { return }
        let epoch = epoch
        setPhase(.launching)
        apply(await resolveIdentity(userInitiated: true), epoch: epoch, wasReady: false)
    }

    /// restartKnock 是「连不上」界面上的「重新敲门」：去连接界面，凭据不动，用户可以换一条链接。
    public func restartKnock() {
        guard case .unreachable = phase else { return }
        setPhase(.needsKnock(.initial))
    }

    // MARK: 连接

    /// connect 用粘贴来的敲门链接连接；返回要给用户看的失败原因，成功返回 nil（状态已经往下走了）。
    public func connect(link: KnockLink) async -> String? {
        await connect(to: link.server, secret: link.secret)
    }

    /// connect 用服务器地址与口令敲门，成功后存下它们，再问服务器我是谁。失败时状态与已有的凭据都不动。
    /// 同一时刻只做一次；进行中再调用立刻返回 nil。
    public func connect(to address: ServerAddress, secret: GateSecret) async -> String? {
        guard !isConnecting else { return nil }
        isConnecting = true
        defer { isConnecting = false }

        log.record(.knockStarted(silent: false))
        let token: GateToken
        do {
            token = try await gateService(for: address).knock(secret: secret)
        } catch let failure as KnockFailure {
            log.record(Self.event(for: failure))
            return failure.message
        } catch {
            return nil
        }

        // 门敲开了。先把口令存稳：存不进钥匙串，下次启动就连不上，所以宁可在这里停下。
        do {
            try vault.save(secret: secret)
        } catch {
            log.record(.vaultWriteFailed(.gateSecret))
            return AuthMessages.credentialsNotSaved
        }
        epoch += 1
        let epoch = epoch
        if address != server {
            // 换了一台服务器：旧服务器的会话令牌在新服务器上没有意义，验证码冷却也是旧服务器的。
            credentials.set(session: nil)
            cooldown = CodeCooldown()
        }
        vault.save(server: address)
        credentials.set(gate: token)
        install(server: address)
        log.record(.knockSucceeded)
        apply(await resolveIdentity(userInitiated: true), epoch: epoch, wasReady: false)
        return nil
    }

    /// forgetServer 忘记这台服务器：清空全部凭据与服务器地址，回到连接界面。不通知服务器，会话在服务器上自己到期。
    public func forgetServer() {
        epoch += 1
        silentKnockTask = nil
        rejudgeTask = nil
        credentials.clearAll()
        cooldown = CodeCooldown()
        lastSilentKnock = nil
        install(server: nil)
        log.record(.serverForgotten)
        setPhase(.needsKnock(.initial))
    }

    // MARK: 登录与退出

    /// sendCode 让服务器把验证码发到邮箱；返回要给用户看的失败原因，成功返回 nil。
    /// 这个邮箱还在冷却中就什么也不做（界面上按钮本来就是灰的）。
    public func sendCode(to email: String) async -> String? {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return LoginRules.emailRequired }
        if cooldown.isWaiting(for: address, at: now()) { return nil }
        guard let api else { return Messages.fallbackFailure }
        do {
            let seconds = try await AuthService(api: api).sendCode(email: address)
            cooldown.record(email: address, seconds: seconds, at: now())
            log.record(.codeRequested)
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            await rejudgeIfGateRefused(error)
            return describeError(error, fallback: LoginRules.sendFailed)
        }
    }

    /// signIn 用验证码登录：成功存下会话令牌并进入 ready，返回 nil；失败返回要给用户看的原因，状态不动。
    public func signIn(email: String, code: String) async -> String? {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = LoginRules.normalizedCode(code)
        guard !address.isEmpty else { return LoginRules.emailRequired }
        guard !digits.isEmpty else { return LoginRules.codeRequired }
        guard let api else { return Messages.fallbackFailure }
        do {
            let result = try await AuthService(api: api).login(email: address, code: digits)
            credentials.set(session: result.sessionToken)
            log.record(.signedIn)
            setPhase(.ready(result.identity))
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            await rejudgeIfGateRefused(error)
            return describeError(error, fallback: LoginRules.signInFailed)
        }
    }

    /// signOut 退出登录：让服务器收掉会话（失败也继续），只清本机的会话令牌，去登录界面；口令与门禁令牌留着。
    public func signOut() async {
        guard let api else { return }
        epoch += 1
        _ = try? await AuthService(api: api).logout()
        credentials.set(session: nil)
        log.record(.signedOut)
        setPhase(.needsLogin)
    }

    // MARK: 把「门禁 → 我是谁」走一遍

    /// Resolution 是走完一遍之后的定论。
    private enum Resolution: Equatable {
        case identity(Identity)
        case guest
        case needsKnock(KnockReason)
        /// uncertain 是没有定论：网络、超时、限流、服务器出错、被节流。附给用户看的话。
        case uncertain(String)
        /// cancelled 是调用方取消了，没有结果可用。
        case cancelled
    }

    private enum KnockOutcome: Equatable {
        case renewed
        case rejected
        case noSecret
        case failed(String)
        case cancelled
    }

    private enum Ask {
        case answer(Identity?)
        /// gateDoubt 是门禁令牌可能失效：401「请先登录」，或根本没连上（线上令牌失效时 Caddy 直接断开连接）。
        case gateDoubt(ApiError)
        case failed(String)
        case cancelled
    }

    /// resolveIdentity 先保证门禁令牌可用，再问服务器我是谁；门禁令牌被拒绝时敲一次门换新的再问一次，不会循环。
    private func resolveIdentity(userInitiated: Bool) async -> Resolution {
        var freshlyKnocked = false
        if needsFreshGateToken() {
            switch await silentKnock(userInitiated: userInitiated) {
            case .renewed:
                freshlyKnocked = true
            case .rejected:
                return .needsKnock(.rejected)
            case .noSecret:
                // 没有口令就换不了；令牌若还没过期，先用着。
                guard let token = credentials.gate, token.remaining(at: now()) > 0 else {
                    return .needsKnock(.initial)
                }
            case .failed(let message):
                return .uncertain(message)
            case .cancelled:
                return .cancelled
            }
        }
        while true {
            switch await askIdentity() {
            case .answer(let identity):
                log.record(.identityResolved(signedIn: identity != nil))
                return identity.map(Resolution.identity) ?? .guest
            case .failed(let message):
                return .uncertain(message)
            case .cancelled:
                return .cancelled
            case .gateDoubt(let error):
                if freshlyKnocked {
                    // 刚换的新令牌也被拒绝：再敲只会烧限额，把话说清楚让用户去查手机的时间。
                    return .uncertain(isGateRefusal(error) ? AuthMessages.gateTokenRefusedAgain : error.message)
                }
                switch await silentKnock(userInitiated: userInitiated) {
                case .renewed: freshlyKnocked = true
                case .rejected: return .needsKnock(.rejected)
                case .noSecret: return isGateRefusal(error) ? .needsKnock(.initial) : .uncertain(error.message)
                case .failed(let message): return .uncertain(message)
                case .cancelled: return .cancelled
                }
            }
        }
    }

    private func askIdentity() async -> Ask {
        guard let api else { return .failed(Messages.fallbackFailure) }
        do {
            return .answer(try await AuthService(api: api).me())
        } catch let error as ApiError {
            return isGateRefusal(error) || error.isNetwork ? .gateDoubt(error) : .failed(error.message)
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(Messages.fallbackFailure)
        }
    }

    /// apply 把定论落到 `phase` 上。`wasReady` 为真（运行中重新判定）时，没有定论就保持原状：
    /// 一次断网不值得把正在用的页面换成错误页，下一个操作会再触发判定。
    private func apply(_ resolution: Resolution, epoch: Int, wasReady: Bool) {
        guard epoch == self.epoch else { return }
        switch resolution {
        case .identity(let identity):
            setPhase(.ready(identity))
        case .guest:
            // 门禁通过了却没登录：留着的会话令牌已经失效，丢掉。
            if credentials.session != nil { credentials.set(session: nil) }
            setPhase(.needsLogin)
        case .needsKnock(let reason):
            setPhase(.needsKnock(reason))
        case .uncertain(let message):
            if wasReady {
                log.record(.recheckInconclusive)
            } else {
                setPhase(.unreachable(message))
            }
        case .cancelled:
            break
        }
    }

    // MARK: 静默敲门

    private func needsFreshGateToken() -> Bool {
        guard let token = credentials.gate else { return true }
        return token.remaining(at: now()) < Self.renewalMargin
    }

    /// silentKnock 用已存的口令换新的门禁令牌。单飞：已经有一个在飞就等它的结果；
    /// 自动触发的（非 `userInitiated`）距上一次不足 30 秒就不发，直接说「刚试过」。
    private func silentKnock(userInitiated: Bool) async -> KnockOutcome {
        if let running = silentKnockTask { return await running.value }
        if !userInitiated, let last = lastSilentKnock {
            // 系统时间被往回拨时间隔是负数，不能因此一直被节流。
            let elapsed = now().timeIntervalSince(last)
            if elapsed >= 0, elapsed < Self.minKnockInterval {
                log.record(.knockThrottled)
                return .failed(AuthMessages.knockThrottled)
            }
        }
        let task = Task { [self] in await performSilentKnock() }
        silentKnockTask = task
        let outcome = await task.value
        if silentKnockTask == task { silentKnockTask = nil }
        return outcome
    }

    private func performSilentKnock() async -> KnockOutcome {
        guard let server, let secret = vault.load().secret else { return .noSecret }
        let epoch = epoch
        lastSilentKnock = now()
        log.record(.knockStarted(silent: true))
        do {
            let token = try await gateService(for: server).knock(secret: secret)
            // 等的时候服务器已经被忘记或换掉了：这个令牌属于过去，不能写进现在的状态。
            guard epoch == self.epoch else { return .cancelled }
            credentials.set(gate: token)
            log.record(.knockSucceeded)
            return .renewed
        } catch let failure as KnockFailure {
            guard epoch == self.epoch else { return .cancelled }
            log.record(Self.event(for: failure))
            switch failure {
            case .rejected:
                // 404：口令作废。立刻清掉，别的失败一概不动凭据。
                credentials.clearGate()
                return .rejected
            case .rateLimited, .unreachable:
                return .failed(failure.message)
            }
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(Messages.fallbackFailure)
        }
    }

    // MARK: 未授权

    /// handleUnauthorized 是 `APIClient` 收到「请先登录」的 401 时调用的：只有登录着才需要重新判定。
    private func handleUnauthorized() async {
        guard case .ready = phase else { return }
        await rejudge(wasReady: true)
    }

    /// rejudgeIfGateRefused 在登录界面的请求被门禁挡下时（门禁令牌失效）重新判定一次。
    private func rejudgeIfGateRefused(_ error: any Error) async {
        guard let apiError = error as? ApiError, isGateRefusal(apiError) else { return }
        await rejudge(wasReady: false)
    }

    /// rejudge 单飞地重新判定：同时来了许多个 401 也只问一次 `me`、最多敲一次门，所有调用方等同一个结果。
    private func rejudge(wasReady: Bool) async {
        if let running = rejudgeTask { return await running.value }
        let epoch = epoch
        let task = Task { [self] in
            log.record(.recheckStarted)
            apply(await resolveIdentity(userInitiated: false), epoch: epoch, wasReady: wasReady)
        }
        rejudgeTask = task
        await task.value
        if rejudgeTask == task { rejudgeTask = nil }
    }

    // MARK: 零件

    private func setPhase(_ newPhase: AuthPhase) {
        guard newPhase != phase else { return }
        phase = newPhase
        log.record(.phaseChanged(newPhase.name))
    }

    /// install 让 `server` 与 `api` 对上：服务器没变就沿用，变了或没有就重建。
    private func install(server newServer: ServerAddress?) {
        guard newServer != server || (newServer != nil && api == nil) else { return }
        server = newServer
        guard let newServer else {
            api = nil
            return
        }
        api = APIClient(
            baseURL: newServer.url, transport: transport, credentials: credentials, clock: clock, log: requestLog,
            onUnauthorized: { [weak self] in await self?.handleUnauthorized() })
    }

    private func gateService(for address: ServerAddress) -> GateService {
        GateService(server: address, transport: transport, clock: clock, log: requestLog)
    }

    private static func event(for failure: KnockFailure) -> AuthEvent {
        switch failure {
        case .rejected: .knockRejected
        case .rateLimited: .knockRateLimited
        case .unreachable: .knockUnreachable
        }
    }
}
