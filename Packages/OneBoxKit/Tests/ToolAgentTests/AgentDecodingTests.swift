import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 夹具 JSON 的形状抄自后端 `backend/internal/modules/agent`（`statusView`、会话与快照）与 Web 的 `types.ts`；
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

    @Test("默认夹具：Codex 连着，版本与工作目录都读到了")
    func decodesTheDefaultStatus() throws {
        let status = try load(AgentStatus.self, "status.json")
        #expect(status.connected)
        #expect(status.installed)
        #expect(status.agent == "codex-fixture 1.0.0")
        #expect(status.workdir == "/srv/example-workdir")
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

    // MARK: 会话

    @Test("会话列表：第一页的四个会话，字段齐全，有一个在运行，游标非空")
    func decodesTheThreadList() throws {
        let page = try load(AgentThreadList.self, "threads.json")
        #expect(
            page.threads.map(\.id) == ["fixture-thread-2", "fixture-thread-1", "fixture-thread-3", "fixture-thread-4"]
        )
        #expect(
            page.threads[0]
                == AgentThread(
                    id: "fixture-thread-2", title: "写一个备份脚本", createdAt: "2026-12-09T03:40:00Z",
                    updatedAt: "2026-12-09T03:58:00Z", running: true))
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
        #expect(snapshot.usage.thread == AgentUsageTotals(input: 18234, cached: 12000, output: 1520))
        #expect(snapshot.usage.turns["fixture-turn-2"] == AgentUsageTotals(input: 9234, cached: 6000, output: 820))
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
            #"{"thread":{"id":"t","title":"","created_at":"a","updated_at":"b","running":false},"turns":null,"next_cursor":"","running":false,"live":null,"usage":{"thread":{"input":0,"cached":0,"output":0}},"epoch":"e","seq":0}"#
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
