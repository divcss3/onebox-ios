import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxFixtures

/// 用仓库里真实的 `Fixtures/` 配真的认证状态机走一遍敲门、登录、退出：界面测试与夹具模式的 App 都靠这份夹具扮演服务器，
/// 它回话不对，界面测试就是在测一个不存在的服务器。
@Suite("夹具里的认证流程：真夹具 + 真状态机")
@MainActor
struct FixtureAuthFlowTests {
    private nonisolated static let server = ServerAddress("https://box.example.test")!
    private nonisolated static let secret = GateSecret("FixtureSecret_0000000001")!
    private nonisolated static let session = "FixtureSession_0000000001"

    /// Rig 是一个配好夹具传输的状态机；`signedIn` 为真时保险箱里已经有口令、门禁令牌与会话令牌（对应 `-OneBoxSignedIn YES`）。
    @MainActor
    private struct Rig {
        let auth: AuthStore
        let vault: CredentialVault

        init(scenario: String? = nil, signedIn: Bool = false, knocked: Bool = false) throws {
            let router = try FixtureRouter(root: try Fixture.root(), scenario: scenario)
            vault = CredentialVault(
                secrets: InMemorySecretStore(),
                servers: InMemoryServerAddressStore(signedIn || knocked ? FixtureAuthFlowTests.server : nil))
            if signedIn || knocked {
                try vault.save(secret: FixtureAuthFlowTests.secret)
                try vault.save(gateToken: GateToken("4102444800." + String(repeating: "0", count: 64))!)
            }
            if signedIn { try vault.save(sessionToken: FixtureAuthFlowTests.session) }
            auth = AuthStore(
                vault: vault, transport: FixtureTransport(router: router), log: RecordingAuthLog(),
                requestLog: NoRequestLog())
        }
    }

    @Test("冷启动什么都没存：停在连接界面")
    func coldStartNeedsKnock() async throws {
        let rig = try Rig()

        await rig.auth.start()

        #expect(rig.auth.phase == .needsKnock(.initial))
    }

    @Test("假口令敲开门：进入登录；别的口令得到空 404，提示口令不对或已更换，什么也没记住")
    func knocking() async throws {
        let rig = try Rig()
        await rig.auth.start()
        let wrong = try #require(GateSecret("WrongSecret_000000000002"))

        let rejected = await rig.auth.connect(to: Self.server, secret: wrong)
        #expect(rejected == AuthMessages.knockRejected)
        #expect(rig.auth.phase == .needsKnock(.initial))
        #expect(rig.auth.server == nil)

        let accepted = await rig.auth.connect(to: Self.server, secret: Self.secret)
        #expect(accepted == nil)
        #expect(rig.auth.phase == .needsLogin)
        #expect(rig.auth.server == Self.server)
    }

    @Test("要验证码：带 @ 的邮箱得到 60 秒冷却；不带的得到服务器的原话")
    func askingForACode() async throws {
        let rig = try Rig(knocked: true)
        await rig.auth.start()
        #expect(rig.auth.phase == .needsLogin)

        #expect(await rig.auth.sendCode(to: "not-an-email") == "请输入有效的邮箱地址")
        #expect(await rig.auth.sendCode(to: "me@example.test") == nil)
        #expect(rig.auth.cooldown.remaining(for: "me@example.test", at: Date()) >= 59)
    }

    @Test("登录：123456 进入已登录（超管）；别的码得到「验证码不正确或已过期」，仍停在登录")
    func signingIn() async throws {
        let rig = try Rig(knocked: true)
        await rig.auth.start()

        #expect(await rig.auth.signIn(email: "me@example.test", code: "000000") == Messages.wrongCode)
        #expect(rig.auth.phase == .needsLogin)

        #expect(await rig.auth.signIn(email: "me@example.test", code: "123456") == nil)
        let identity = try #require(rig.auth.identity)
        #expect(identity.email == "me@example.test")
        #expect(identity.isSuper)
    }

    @Test("登录之后重启：会话令牌还在，我是谁说是已登录；退出之后再问就是游客，回到登录")
    func restartAndSignOut() async throws {
        let rig = try Rig(signedIn: true)

        await rig.auth.start()
        #expect(rig.auth.identity?.email == "me@example.test")

        await rig.auth.signOut()
        #expect(rig.auth.phase == .needsLogin)

        await rig.auth.start()
        #expect(rig.auth.phase == .needsLogin, "会话令牌清掉之后，夹具里的我是谁就该是游客")
    }

    @Test("场景 noapps：登录进来的是一个没有任何授权的成员")
    func memberWithoutApps() async throws {
        let rig = try Rig(scenario: "noapps", knocked: true)
        await rig.auth.start()

        #expect(await rig.auth.signIn(email: "member@example.test", code: "123456") == nil)

        let identity = try #require(rig.auth.identity)
        #expect(identity.isSuper == false)
        #expect(identity.apps.isEmpty)
        #expect(identity.email == "member@example.test")
    }

    @Test("场景 noapps：已登录的启动直接是没有授权的成员；没有会话仍是游客")
    func memberWithoutAppsOnRestart() async throws {
        let signedIn = try Rig(scenario: "noapps", signedIn: true)
        await signedIn.auth.start()
        #expect(signedIn.auth.identity?.isSuper == false)
        #expect(signedIn.auth.identity?.apps == [])

        let guest = try Rig(scenario: "noapps", knocked: true)
        await guest.auth.start()
        #expect(guest.auth.phase == .needsLogin)
    }

    @Test("场景 gate-rejected：门禁令牌被拒、再敲门也被拒，启动落回连接界面，并说口令不对或已更换")
    func theSecretWasChangedOnTheServer() async throws {
        let rig = try Rig(scenario: "gate-rejected", signedIn: true)

        await rig.auth.start()

        #expect(rig.auth.phase == .needsKnock(.rejected))
    }

    @Test("场景 unreachable：所有请求都超时，启动落在「连不上」，凭据一个没清")
    func everythingTimesOut() async throws {
        let rig = try Rig(scenario: "unreachable", signedIn: true)

        await rig.auth.start()

        #expect(rig.auth.phase == .unreachable(Messages.requestTimeout))
        let kept = rig.vault.load()
        #expect(kept.secret != nil)
        #expect(kept.sessionToken == Self.session)
    }
}
