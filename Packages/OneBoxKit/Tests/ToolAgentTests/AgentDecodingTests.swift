import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 夹具 JSON 的形状抄自后端 `backend/internal/modules/agent`（`statusView`、`balanceView`、`quotaView`、会话与快照）与 Web 的 `types.ts`；
/// 这里证明每个字段都落到对应的属性上，后端偷偷改了键名或类型时这里先红。
struct AgentDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func load<Value: Decodable>(_ type: Value.Type, _ file: String) throws -> Value {
        try Fixture.decode(Envelope<Value>.self, from: "agent/\(file)").data
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    // MARK: 状态

    @Test("默认夹具：Codex 连着，两家服务商都能用，OpenRouter 带着模型")
    func decodesTheDefaultStatus() throws {
        let status = try load(AgentStatus.self, "status.json")
        #expect(status.connected)
        #expect(status.installed)
        #expect(status.agent == "codex-fixture 1.0.0")
        #expect(status.workdir == "/srv/example-workdir")
        #expect(status.notes.isEmpty)
        #expect(
            status.providers == [
                AgentProviderInfo(id: .deepseek, name: "DeepSeek", ready: true, model: "", problem: ""),
                AgentProviderInfo(
                    id: .openrouter, name: "OpenRouter", ready: true, model: "fixture/model-a:free", problem: ""),
            ])
    }

    @Test("没连上与没安装是两种夹具：版本为空，installed 分得开")
    func decodesTheDownStatuses() throws {
        let down = try load(AgentStatus.self, "status-disconnected.json")
        #expect(!down.connected)
        #expect(down.installed)
        #expect(down.agent.isEmpty)
        let missing = try load(AgentStatus.self, "status-not-installed.json")
        #expect(!missing.connected)
        #expect(!missing.installed)
        #expect(missing.workdir.isEmpty)
    }

    @Test("服务商没配好时 ready 为假，原因在 problem 里；提醒原样读出")
    func decodesProviderProblemsAndNotes() throws {
        let notReady = try load(AgentStatus.self, "status-provider-not-ready.json")
        let openRouter = try #require(notReady.providers.first { $0.id == .openrouter })
        #expect(!openRouter.ready)
        #expect(openRouter.model.isEmpty)
        #expect(openRouter.problem.contains("OpenRouter"))
        let noted = try load(AgentStatus.self, "status-notes.json")
        #expect(noted.notes.count == 2)
        #expect(noted.notes[1] == "节假日数据还没有取到，峰谷价按工作日估算")
    }

    @Test("后端把空切片写成 null：notes 与 providers 缺了或为 null 都读成空")
    func nullSlicesAreEmpty() throws {
        let status = try decode(
            AgentStatus.self,
            #"{"connected":false,"installed":false,"agent":"","workdir":"","notes":null,"providers":null}"#)
        #expect(status.notes.isEmpty)
        #expect(status.providers.isEmpty)
        let bare = try decode(
            AgentStatus.self, #"{"connected":true,"installed":true,"agent":"x","workdir":""}"#)
        #expect(bare.notes.isEmpty)
        #expect(bare.providers.isEmpty)
    }

    @Test("不认识的服务商 id 原样留着，不会让整份状态读不出来")
    func keepsAnUnknownProvider() throws {
        let status = try decode(
            AgentStatus.self,
            #"{"connected":true,"installed":true,"agent":"x","workdir":"","notes":[],"providers":[{"id":"future","name":"Future","ready":true,"model":"m","problem":""}]}"#
        )
        #expect(status.providers.first?.id == AgentProvider(rawValue: "future"))
        #expect(status.providers.first?.id != .openrouter)
    }

    // MARK: 账户读数

    @Test("余额：充足、不足、没配 Key、读失败四种夹具各读出 state 与数字")
    func decodesTheBalances() throws {
        let ok = try load(AgentBalance.self, "balance.json")
        #expect(ok.state == .ok)
        #expect(ok.available)
        #expect(ok.currency == "CNY")
        #expect(ok.total == "18.79")
        #expect(ok.granted == "0.00")
        #expect(ok.toppedUp == "18.79")
        #expect(ok.checkedAt == "2026-12-09T04:00:00Z")
        let low = try load(AgentBalance.self, "balance-low.json")
        #expect(low.state == .ok)
        #expect(!low.available)
        #expect(low.total == "0.00")
        let noKey = try load(AgentBalance.self, "balance-no-key.json")
        #expect(noKey.state == .noKey)
        #expect(noKey.message.contains("DeepSeek"))
        let failed = try load(AgentBalance.self, "balance-failed.json")
        #expect(failed.state == .failed)
        #expect(failed.message.contains("连接超时"))
    }

    @Test("剩余次数：充足、用完、没报次数、没配 Key、读失败五种夹具")
    func decodesTheQuotas() throws {
        let ok = try load(AgentQuota.self, "quota.json")
        #expect(ok.state == .ok)
        #expect(ok.remaining == 37)
        #expect(ok.limit == 50)
        #expect(try load(AgentQuota.self, "quota-exhausted.json").remaining == 0)
        #expect(try load(AgentQuota.self, "quota-none.json").state == .none)
        #expect(try load(AgentQuota.self, "quota-no-key.json").state == .noKey)
        let failed = try load(AgentQuota.self, "quota-failed.json")
        #expect(failed.state == .failed)
        #expect(failed.message.contains("OpenRouter"))
    }

    @Test("不认识的账户读数状态当读失败：界面照样摆出 message")
    func anUnknownReadingStateIsAFailure() throws {
        let balance = try decode(
            AgentBalance.self,
            #"{"state":"future","available":false,"currency":"","total":"","granted":"","topped_up":"","message":"原因","checked_at":""}"#
        )
        #expect(balance.state == .failed)
        #expect(balance.message == "原因")
        let quota = try decode(
            AgentQuota.self, #"{"state":"future","remaining":0,"limit":0,"message":"原因","checked_at":""}"#)
        #expect(quota.state == .failed)
    }

    // MARK: 会话

    @Test("会话列表：第一页的四个会话，字段齐全，OpenRouter 的会话在运行，游标非空")
    func decodesTheThreadList() throws {
        let page = try load(AgentThreadList.self, "threads.json")
        #expect(
            page.threads.map(\.id) == ["fixture-thread-2", "fixture-thread-1", "fixture-thread-3", "fixture-thread-4"])
        #expect(
            page.threads[0]
                == AgentThread(
                    id: "fixture-thread-2", title: "写一个备份脚本", createdAt: "2026-12-09T03:40:00Z",
                    updatedAt: "2026-12-09T03:58:00Z", provider: .openrouter, running: true))
        #expect(page.threads[2].title.isEmpty)
        #expect(page.nextCursor == "2026-12-07T09:00:00Z|fixture-thread-4")
    }

    @Test("第二页没有游标；空列表与空切片（null）都读成没有会话")
    func decodesTheLastPageAndEmptyLists() throws {
        let last = try load(AgentThreadList.self, "threads-page2.json")
        #expect(last.threads.map(\.id) == ["fixture-thread-5", "fixture-thread-6"])
        #expect(last.nextCursor.isEmpty)
        #expect(try load(AgentThreadList.self, "threads-empty.json").threads.isEmpty)
        #expect(try decode(AgentThreadList.self, #"{"threads":null,"next_cursor":""}"#).threads.isEmpty)
    }

    @Test("新建会话的回应带着会话与第一个回合的编号；改名回的是改名后的会话；发消息回新回合的编号")
    func decodesTheWriteReplies() throws {
        let created = try load(AgentCreatedThread.self, "thread-created.json")
        #expect(created.thread.id == "fixture-thread-new")
        #expect(created.thread.provider == .openrouter)
        #expect(created.thread.running)
        #expect(created.turnID == "fixture-turn-new")
        let renamed = try load(AgentThread.self, "thread-renamed.json")
        #expect(renamed.id == "fixture-thread-1")
        #expect(renamed.title == "磁盘占用排查（已改名）")
        #expect(try load(AgentStartedTurn.self, "turn-started.json").turnID == "fixture-turn-next")
    }

    // MARK: 快照

    @Test("快照：会话、两个回合、累计用量与各回合用量、接事件流的位置都读到了")
    func decodesTheSnapshot() throws {
        let snapshot = try load(AgentSnapshot.self, "snapshot.json")
        #expect(snapshot.thread.id == "fixture-thread-1")
        #expect(snapshot.turns.count == 2)
        #expect(snapshot.turns[0].objectValue?["id"]?.stringValue == "fixture-turn-1")
        #expect(snapshot.nextCursor == "fixture-turns-cursor")
        #expect(!snapshot.running)
        #expect(snapshot.live == nil)
        #expect(snapshot.usage.thread == AgentUsageTotals(input: 18234, cached: 12000, output: 1520, cost: 0.0123))
        #expect(
            snapshot.usage.turns["fixture-turn-2"]
                == AgentUsageTotals(input: 9234, cached: 6000, output: 820, cost: 0.0062))
        #expect(snapshot.epoch == "fixture-epoch-1")
        #expect(snapshot.seq == 14)
    }

    @Test("进行中的快照：live 带着回合编号与五条事件，事件的参数留成原样的 JSON")
    func decodesALiveSnapshot() throws {
        let snapshot = try load(AgentSnapshot.self, "snapshot-running.json")
        #expect(snapshot.running)
        let live = try #require(snapshot.live)
        #expect(live.turnID == "fixture-turn-4")
        #expect(!live.partial)
        #expect(live.events.map(\.seq) == [1, 2, 3, 4, 5])
        #expect(live.events.first?.method == "turn/started")
        #expect(live.events.first?.params.objectValue?["threadId"]?.stringValue == "fixture-thread-2")
    }

    @Test("更早的一页回合：回合、游标与用量")
    func decodesATurnsPage() throws {
        let page = try load(AgentTurnsPage.self, "turns-page.json")
        #expect(page.turns.count == 1)
        #expect(page.nextCursor.isEmpty)
        #expect(page.usage.thread.input == 18234)
        #expect(page.usage.turns["fixture-turn-0"]?.output == 40)
    }

    @Test("快照里的 live 为 null、turns 为 null 与缺 turns 的用量都能读")
    func tolerantSnapshots() throws {
        let snapshot = try decode(
            AgentSnapshot.self,
            #"{"thread":{"id":"t","title":"","created_at":"a","updated_at":"b","provider":"deepseek","running":false},"turns":null,"next_cursor":"","running":false,"live":null,"usage":{"thread":{"input":0,"cached":0,"output":0,"cost":0}},"epoch":"e","seq":0}"#
        )
        #expect(snapshot.turns.isEmpty)
        #expect(snapshot.live == nil)
        #expect(snapshot.usage.turns.isEmpty)
    }

    // MARK: 错误回应

    @Test("夹具里的两个错误回应是 4xx 或 5xx 的信封：code 与 message 都在")
    func decodesTheErrorEnvelopes() throws {
        struct Failure: Decodable {
            let code: Int
            let message: String
        }
        let busy = try Fixture.decode(Failure.self, from: "agent/error-busy.json")
        #expect(busy.code == 409)
        #expect(busy.message.contains("停止"))
        let down = try Fixture.decode(Failure.self, from: "agent/error-not-connected.json")
        #expect(down.code == 503)
        #expect(down.message.hasPrefix("没连上 Codex 服务"))
    }
}
