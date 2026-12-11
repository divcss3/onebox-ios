import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxFixtures
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 用仓库里真实的 `Fixtures/` 配真的接口层与会话模型走一遍：界面测试与夹具模式的 App 都靠这份夹具扮演服务器，
/// 它回话不对，界面测试就是在测一个不存在的服务器。请求只发给夹具传输，不连任何服务器，更不会向真实的 Codex 发消息。
@MainActor
struct AgentSessionFixtureTests {
    /// Rig 的网络时钟（空闲超时、夹具心跳）与会话的时钟（攒一批、退避）分开：网络那头永远挂着计时器，混在一起就等不到「攒一批」的那个。
    @MainActor private struct Rig {
        let session: AgentSessionModel
        let toasts: ToastCenter
        let clock: ManualClock

        init(scenario: String? = nil) throws {
            let router = try FixtureRouter(root: try Fixture.root(), scenario: scenario)
            let networkClock = ManualClock()
            let client = APIClient(
                baseURL: URL(string: "https://box.example.test")!,
                transport: FixtureTransport(router: router, clock: networkClock), credentials: StubCredentials(),
                clock: networkClock, log: RecordingRequestLog())
            let api = LiveAgentAPI(client: client)
            toasts = ToastCenter(clock: ManualClock())
            clock = ManualClock()
            session = AgentSessionModel(api: api, stream: api, toasts: toasts, clock: clock)
        }

        /// flush 等「稍后一起画」的计时挂上，再让它走完。
        func flush() async {
            #expect(await clock.waitForSleepers())
            await clock.advance(by: AgentSessionModel.flushInterval)
        }
    }

    // MARK: 读

    @Test("有历史的会话：各种条目都还原出来，更早的回合还有，事件流连上了")
    func opensAConversationWithHistory() async throws {
        let rig = try Rig()

        await rig.session.open("fixture-thread-1")

        let session = rig.session
        #expect(session.phase == .ready)
        #expect(session.thread?.title == "排查磁盘占用")
        #expect(session.turns.map(\.id) == ["fixture-turn-1", "fixture-turn-2"])
        #expect(session.turns.map(\.status) == [.completed, .completed])
        #expect(
            session.turns[0].items.map(kindName) == ["userMessage", "reasoning", "command", "command", "agentMessage"])
        #expect(
            session.turns[1].items.map(kindName) == [
                "userMessage", "plan", "fileChange", "command", "toolCall", "webSearch", "notice", "agentMessage",
            ])
        #expect(session.hasOlder)
        #expect(!session.running)
        #expect(session.usage.thread == makeTotals(18234, 12000, 1520, 0.0123))
        #expect(session.usage.turns.keys.sorted() == ["fixture-turn-1", "fixture-turn-2"])
        #expect(await eventually { session.link == .live })
        #expect(rig.toasts.toasts.isEmpty)
    }

    @Test("条目里的细节：失败的命令带退出码，文件修改带路径与种类，工具调用带名字，上下文整理成提示")
    func theDetailsOfTheItemsSurvive() async throws {
        let rig = try Rig()
        await rig.session.open("fixture-thread-1")
        let items = rig.session.turns[1].items

        guard case .command(let failed) = items[3] else { throw WrongItem(expected: "命令") }
        #expect(failed.status == .failed)
        #expect(failed.exitCode == 1)
        #expect(failed.output == "find: '/var/log/private': Permission denied\n")
        guard case .fileChange(let change) = items[2] else { throw WrongItem(expected: "文件修改") }
        #expect(change.changes.map(\.path) == ["/srv/example-workdir/cleanup.sh"])
        #expect(change.changes.map(\.kind) == [.add])
        guard case .toolCall(let call) = items[4] else { throw WrongItem(expected: "工具调用") }
        #expect(call.name == "fixture/lookup")
        #expect(call.status == .completed)
        guard case .webSearch(_, let query) = items[5] else { throw WrongItem(expected: "搜索") }
        #expect(query == "find -mtime 参数的含义")
        #expect(items[6].text == AgentMessages.contextCompacted)
        #expect(items[1].text == "1. 列出可以清理的文件\n2. 写清理脚本\n3. 试运行并确认结果")
    }

    @Test("正在进行的回合：事件流接着往下送，回答继续长、命令收尾、用量更新，回合仍在进行")
    func continuesARunningTurnFromTheStream() async throws {
        let rig = try Rig()

        await rig.session.open("fixture-thread-2")
        let session = rig.session
        #expect(session.running)
        #expect(session.thread?.provider == .openrouter)
        #expect(session.turns.map(\.id) == ["fixture-turn-3", "fixture-turn-4"])

        // 用量事件当场生效，它排在后面：它到了，前面两帧已经排进「稍后一起画」的队里。
        #expect(await eventually { session.usage.turns["fixture-turn-4"] != nil })
        await rig.flush()

        let live = session.turns[1]
        #expect(live.status == .inProgress)
        #expect(live.items.map(kindName) == ["userMessage", "command", "agentMessage"])
        #expect(live.items[0].text == "备份到本机的另一块盘")
        guard case .command(let command) = live.items[1] else { throw WrongItem(expected: "命令") }
        #expect(command.status == .completed)
        #expect(command.exitCode == 0)
        #expect(command.output == "NAME   SIZE MOUNTPOINT\nsda    100G\nsdb    500G /srv/data\n")
        #expect(live.items[2].text == "我先看看有哪些盘，再决定备份放在哪一块。")
        #expect(session.usage.thread == makeTotals(2400, 0, 260, 0))
        #expect(session.usage.turns["fixture-turn-4"] == makeTotals(300, 0, 80, 0))
        #expect(session.running)
    }

    @Test("往前翻页：更早的回合放在前面，翻到头了")
    func loadsTheOlderTurns() async throws {
        let rig = try Rig()
        await rig.session.open("fixture-thread-1")

        await rig.session.loadOlder()

        #expect(rig.session.turns.map(\.id) == ["fixture-turn-0", "fixture-turn-1", "fixture-turn-2"])
        #expect(!rig.session.hasOlder)
        #expect(rig.session.olderError == "")
        #expect(rig.session.usage.turns["fixture-turn-0"] == makeTotals(600, 0, 40, 0.0004))
    }

    @Test("服务器不认识的会话：说它没了，不去接事件流")
    func aThreadTheServerDoesNotKnowIsGone() async throws {
        let rig = try Rig(scenario: "thread-gone")

        await rig.session.open("fixture-thread-1")

        #expect(rig.session.phase == .gone)
        #expect(rig.session.failure == "会话不存在")
        #expect(rig.session.turns.isEmpty)
    }

    // MARK: 写

    @Test(
        "「允许修改文件」的取值原样到服务器：夹具按请求体里的 allow_write 选回应",
        arguments: [(false, "fixture-turn-next"), (true, "fixture-turn-write")])
    func theWritePermissionReachesTheServerAsGiven(allowWrite: Bool, turnID: String) async throws {
        let rig = try Rig()
        await rig.session.open("fixture-thread-1")

        let sent = await rig.session.send("继续", allowWrite: allowWrite)

        #expect(sent)
        #expect(rig.session.turns.map(\.id) == ["fixture-turn-1", "fixture-turn-2", turnID])
        #expect(rig.session.running)
        #expect(rig.toasts.toasts.isEmpty)
    }

    @Test("服务器说上一条还没回复完：原话弹成提示，不加回合")
    func aBusyServerIsReportedInItsOwnWords() async throws {
        let rig = try Rig(scenario: "send-busy")
        await rig.session.open("fixture-thread-1")

        let sent = await rig.session.send("再来")

        #expect(!sent)
        #expect(rig.session.turns.count == 2)
        #expect(rig.toasts.toasts.map(\.message) == ["上一条还没回复完，可以先点「停止」"])
    }

    @Test("Codex 没连上：服务器的原话弹成提示")
    func aServiceThatIsDownIsReportedInItsOwnWords() async throws {
        let rig = try Rig(scenario: "send-error")
        await rig.session.open("fixture-thread-1")

        let sent = await rig.session.send("再来")

        #expect(!sent)
        #expect(rig.toasts.toasts.first?.message.hasPrefix("没连上 Codex 服务") == true)
    }

    @Test("停止：请求发得出去，没有任何提示")
    func interruptingSucceedsQuietly() async throws {
        let rig = try Rig()
        await rig.session.open("fixture-thread-2")

        await rig.session.interrupt()

        #expect(rig.toasts.toasts.isEmpty)
    }
}

/// kindName 是条目的种类名，用来在一行里核对一个回合都有些什么。
private func kindName(_ item: AgentItem) -> String {
    switch item {
    case .userMessage: "userMessage"
    case .agentMessage: "agentMessage"
    case .reasoning: "reasoning"
    case .plan: "plan"
    case .command: "command"
    case .fileChange: "fileChange"
    case .toolCall: "toolCall"
    case .webSearch: "webSearch"
    case .notice: "notice"
    }
}
