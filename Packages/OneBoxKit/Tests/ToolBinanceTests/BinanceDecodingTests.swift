import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 夹具 JSON 的形状抄自云服务的 `state.go`、后端的 `module.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct BinanceDecodingTests {
    private struct Envelope: Decodable { let data: BinanceReply }

    private func reply(_ file: String) throws -> BinanceReply {
        try Fixture.decode(Envelope.self, from: "binance/\(file)").data
    }

    private func current(_ file: String) throws -> BinanceState {
        guard case .current(let state) = try reply(file).state else {
            Issue.record("\(file) 里没有认得的状态")
            throw CancellationError()
        }
        return state
    }

    // MARK: 默认夹具

    @Test("默认夹具：线正常，状态认得，统计在")
    func decodeDefault() throws {
        let value = try reply("state.json")
        #expect(value.link == BinanceLink(status: "ok", message: ""))
        #expect(value.stats != nil)
        guard case .current = value.state else {
            Issue.record("应该认得")
            return
        }
    }

    @Test("状态的顶层字段：合约、杠杆、保证金模式、时间、行情与账户")
    func topLevelFields() throws {
        let state = try current("state.json")
        #expect(state.symbol == "QQQUSDT")
        #expect(state.leverage == 10)
        #expect(state.margin == "cross")
        #expect(state.serverTime == 1_796_726_400_000)
        #expect(state.observedAt == 1_796_726_399_000)
        #expect(!state.stale)
        #expect(state.ready)
        #expect(state.problem == nil)
        #expect(state.market == BinanceMarket(last: 612.34))
        #expect(state.account == BinanceAccount(wallet: 1250.5, available: 980.25))
        #expect(state.limits == BinanceLimits(maxQty: 3))
    }

    @Test("多头持仓：每个字段，含止盈单")
    func longPosition() throws {
        let position = try #require(try current("state.json").long.position)
        #expect(position.side == .long)
        #expect(position.qty == 1.5)
        #expect(position.entry == 605.2)
        #expect(position.mark == 612.34)
        #expect(position.unrealized == 10.71)
        #expect(position.liquidation == 520.15)
        #expect(position.managed)
        #expect(position.tpUSD == 15)
        #expect(position.tp == BinanceProtect(price: 615.2, status: "working", error: nil))
    }

    @Test("一多一空：空头的亏损与它自己的止盈价")
    func shortPosition() throws {
        let state = try current("state.json")
        let position = try #require(state.short.position)
        #expect(position.side == .short)
        #expect(position.unrealized == -3.47)
        #expect(position.tp?.price == 598)
        #expect(state.long.entry == nil)
        #expect(state.short.entry == nil)
    }

    @Test("五个操作各有各的可用与原因")
    func actions() throws {
        let long = try current("state.json").long.actions
        #expect(long.open == BinanceAction(allowed: false, reason: "多头已经有持仓，请使用「加仓」"))
        #expect(long.add == BinanceAction(allowed: true, reason: nil))
        #expect(long.cancel == BinanceAction(allowed: false, reason: "多头当前没有未成交的开仓单"))
        #expect(long.tp == BinanceAction(allowed: true, reason: nil))
        #expect(long.close == BinanceAction(allowed: true, reason: nil))
    }

    @Test("一键平仓之后的回应：平仓单挂在现价之上 0.1 美元，是持仓的止盈单位置；事件记着这张单")
    func decodeClosed() throws {
        let state = try current("reply-close.json")
        let position = try #require(state.long.position)
        #expect(position.tp == BinanceProtect(price: 612.44, status: "working", error: nil))
        #expect(state.events.first?.message == "已挂多头平仓单：卖出 1.5 张，价格 612.44")
        #expect(state.long.actions.close == BinanceAction(allowed: true, reason: nil))
    }

    @Test("事件：时间是毫秒，新的在前")
    func events() throws {
        let events = try current("state.json").events
        #expect(events.count == 3)
        #expect(events[0] == BinanceEvent(at: 1_796_726_390_000, message: "已挂出多头止盈单，价格 615.20"))
    }

    @Test("收益统计：起始资金、当前资金与四段时间，收益率的键是 return")
    func stats() throws {
        let stats = try #require(try reply("state.json").stats)
        #expect(stats.startCapital == 1000)
        #expect(stats.capital == 1250.5)
        #expect(stats.total == BinancePeriod(label: "total", pnl: 250.5, opening: 1000, ratio: 0.2505))
        #expect(stats.today.label == "2026-12-08")
        #expect(stats.today.ratio == 0.009966)
        #expect(stats.month.pnl == -30.2)
        #expect(stats.year.label == "2026")
    }

    // MARK: 其他夹具

    @Test("空仓夹具：没有持仓与挂单，事件是 null 读成空，账本还没开始记所以没有统计")
    func decodeFlat() throws {
        let value = try reply("state-flat.json")
        guard case .current(let state) = value.state else {
            Issue.record("应该认得")
            return
        }
        #expect(state.long.position == nil)
        #expect(state.long.entry == nil)
        #expect(state.short.position == nil)
        #expect(state.events.isEmpty)
        #expect(value.stats == nil)
        #expect(state.long.actions.open.allowed)
        #expect(state.long.actions.add.reason == "当前没有多头持仓，无法加仓")
        #expect(state.long.actions.close == BinanceAction(allowed: false, reason: "当前没有多头持仓，没有仓位可以平"))
        #expect(state.short.actions.close == BinanceAction(allowed: false, reason: "当前没有空头持仓，没有仓位可以平"))
    }

    @Test("挂单夹具：多头只有一张开仓单，空头持仓上挂着一张核实中的加仓单")
    func decodePending() throws {
        let state = try current("state-pending.json")
        #expect(state.long.position == nil)
        #expect(
            state.long.entry
                == BinanceEntry(side: .long, qty: 1, filled: 0.3, price: 611.9, status: "working", ageSec: 12))
        #expect(state.short.position != nil)
        #expect(state.short.entry?.status == BinanceEntry.verifying)
        #expect(state.short.entry?.ageSec == 47)
    }

    @Test("不是 OneBox 开的持仓夹具：没有止盈单与目标，强平价是 0，另一个方向的强平价高得碰不到")
    func decodeUnmanaged() throws {
        let state = try current("state-unmanaged.json")
        let position = try #require(state.long.position)
        #expect(!position.managed)
        #expect(position.tp == nil)
        #expect(position.tpUSD == 0)
        #expect(position.liquidation == 0)
        #expect(state.short.position?.liquidation == 150_000)
    }

    @Test("数据中断夹具：stale 为真，所有操作都被云服务停了")
    func decodeStale() throws {
        let state = try current("state-stale.json")
        #expect(state.stale)
        #expect(state.long.actions.open.reason == "与币安的数据已经中断超过 10 秒，暂时不能操作；恢复后会自动可用")
        #expect(state.short.actions.tp?.allowed == false)
        #expect(state.short.actions.close?.allowed == false)
        #expect(state.short.actions.close?.reason == state.short.actions.open.reason)
    }

    @Test("云服务说不能下单的夹具：problem 带代号与原话，没有行情与余额，保证金模式是逐仓")
    func decodeProblem() throws {
        let state = try current("state-problem.json")
        #expect(!state.ready)
        #expect(state.problem?.code == "one_way_mode")
        #expect(state.problem?.message.contains("双向持仓") == true)
        #expect(state.market == nil)
        #expect(state.account == nil)
        #expect(state.margin == "isolated")
    }

    @Test("连不上云服务的夹具：线的状态与原话，没有状态，账本的统计照常在")
    func decodeUnreachable() throws {
        let value = try reply("state-unreachable.json")
        #expect(value.link.status == "unreachable")
        #expect(value.link.message.hasPrefix("连不上云服务"))
        #expect(value.state == .absent)
        #expect(value.stats != nil)
    }

    @Test("还没配置的夹具：线是 not_configured，没有状态也没有统计")
    func decodeNotConfigured() throws {
        let value = try reply("state-not-configured.json")
        #expect(value.link.status == BinanceLink.notConfigured)
        #expect(value.state == .absent)
        #expect(value.stats == nil)
    }

    @Test("连接有问题而状态还在的夹具：线是 rejected，状态照读")
    func decodeDegraded() throws {
        let value = try reply("state-degraded.json")
        #expect(value.link.status == "rejected")
        guard case .current = value.state else {
            Issue.record("应该认得")
            return
        }
    }

    @Test("单向持仓的老版本云服务：状态里没有多头和空头，读成「版本太旧」而不是解码失败")
    func decodeOutdated() throws {
        let value = try reply("state-outdated.json")
        #expect(value.state == .outdated)
        #expect(value.link.status == "ok")
        #expect(value.stats != nil)
    }

    @Test("OneBox 自己读失败的夹具：信封是 500 加那句话，data 是 null")
    func decodeFailureEnvelope() throws {
        struct Failure: Decodable {
            let code: Int
            let message: String
        }
        let failure = try Fixture.decode(Failure.self, from: "binance/state-error.json")
        #expect(failure.code == 500)
        #expect(failure.message == "币安服务暂时读不出状态")
    }

    // MARK: 容错

    private func decode(_ json: String) throws -> BinanceReply {
        try JSONDecoder().decode(BinanceReply.self, from: Data(json.utf8))
    }

    private let link = #""link":{"status":"ok","message":""}"#

    @Test("没有 state 这个键与值是 null 一样：没有状态")
    func missingStateIsAbsent() throws {
        #expect(try decode("{\(link),\"stats\":null}").state == .absent)
        #expect(try decode("{\(link),\"state\":null,\"stats\":null}").state == .absent)
    }

    @Test("只有一个方向是对象也算不认得：必须多头与空头都在")
    func bothSidesAreRequired() throws {
        let onlyLong = #"{"link":{"status":"ok","message":""},"state":{"long":{"position":null}}}"#
        #expect(try decode(onlyLong).state == .outdated)
        let nullShort = #"{"link":{"status":"ok","message":""},"state":{"long":{},"short":null}}"#
        #expect(try decode(nullShort).state == .outdated)
        let onlyShort = #"{"link":{"status":"ok","message":""},"state":{"short":{"position":null}}}"#
        #expect(try decode(onlyShort).state == .outdated)
        let nullLong = #"{"link":{"status":"ok","message":""},"state":{"long":null,"short":{}}}"#
        #expect(try decode(nullLong).state == .outdated)
    }

    @Test("旧版云服务不回 margin 与 actions.tp、actions.close、持仓上没有 tp_usd：缺的当作没有，不是失败")
    func olderFieldsMayBeMissing() throws {
        let json = """
            {"link":{"status":"ok","message":""},"state":{"symbol":"QQQUSDT","leverage":5,"server_time":1,"observed_at":1,\
            "stale":false,"ready":true,"problem":null,"market":null,"account":null,"limits":{"max_qty":3},\
            "long":{"position":{"side":"long","qty":1,"entry":600,"mark":601,"unrealized":1,"liquidation":0,"managed":true,"tp":null},\
            "entry":null,"actions":{"open":{"allowed":false},"add":{"allowed":true},"cancel":{"allowed":false}}},\
            "short":{"position":null,"entry":null,"actions":{"open":{"allowed":true},"add":{"allowed":false},"cancel":{"allowed":false}}},\
            "events":null},"stats":null}
            """
        guard case .current(let state) = try decode(json).state else {
            Issue.record("应该认得")
            return
        }
        #expect(state.margin == nil)
        #expect(state.long.actions.tp == nil)
        #expect(state.long.actions.close == nil)
        #expect(state.long.position?.tpUSD == 0)
        #expect(state.events.isEmpty)
    }

    @Test("认得的状态里出现不认得的方向，是解码失败：由页面写成读失败，而不是悄悄猜")
    func anUnknownSideFails() {
        let json = """
            {"link":{"status":"ok","message":""},"state":{"symbol":"QQQUSDT","leverage":5,"server_time":1,"observed_at":1,\
            "stale":false,"ready":true,"problem":null,"market":null,"account":null,"limits":{"max_qty":3},\
            "long":{"position":{"side":"both","qty":1,"entry":600,"mark":601,"unrealized":1,"liquidation":0,"managed":true},\
            "entry":null,"actions":{"open":{"allowed":false},"add":{"allowed":true},"cancel":{"allowed":false}}},\
            "short":{"position":null,"entry":null,"actions":{"open":{"allowed":true},"add":{"allowed":false},"cancel":{"allowed":false}}},\
            "events":[]},"stats":null}
            """
        #expect(throws: DecodingError.self) { try decode(json) }
    }

    // MARK: 按方向取

    @Test("按方向取各自的状态")
    func subscriptBySide() throws {
        let state = try current("state-pending.json")
        #expect(state[.long] == state.long)
        #expect(state[.short] == state.short)
    }
}
