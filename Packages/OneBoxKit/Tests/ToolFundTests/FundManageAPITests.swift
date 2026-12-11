import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 流水与写操作的接口：方法、路径、请求体与时限逐条对着 Web 的 `api/funds.ts`。
struct FundManageAPITests {
    /// body 把请求体当 JSON 读出来：键的顺序不是接口契约，比较内容就够了。
    private func body(_ sent: StubTransport.SentRequest) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: try #require(sent.body))
    }

    private func fixture(_ name: String) throws -> String {
        String(decoding: try Fixture.data("fund/\(name)"), as: UTF8.self)
    }

    // MARK: 流水

    @Test("读流水走 GET /api/fund/funds/:id/transactions，不带请求体")
    func readsTransactions() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/fund/funds/7/transactions", .json(try fixture("transactions.json")))
        let list = try await LiveFundAPI(client: h.api).transactions(fundID: 7)
        #expect(list.map(\.id) == [21, 18, 12, 1])
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/fund/funds/7/transactions")
        #expect(sent.body == nil)
    }

    // MARK: 添加、改名、定投、校准

    @Test("添加基金：POST /api/fund/funds，键是下划线写法，没填的项不发，时限放宽到 60 秒")
    func addsAFund() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds", .json(try fixture("add.json")))
        try await LiveFundAPI(client: h.api).addFund(
            AddFundInput(code: "000001", name: nil, shares: 100, holdingReturn: -5.5, dcaAmount: nil))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(
            try body(sent)
                == .object(["code": .string("000001"), "shares": .number(100), "holding_return": .number(-5.5)]))
        #expect(sent.urlRequest.timeoutInterval == 60)
    }

    @Test("添加基金只填了代码：请求体里只有 code")
    func addsWithOnlyTheCode() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds", .json(try fixture("add.json")))
        try await LiveFundAPI(client: h.api).addFund(AddFundInput(code: "000001"))
        #expect(try body(try #require(h.transport.lastRequest)) == .object(["code": .string("000001")]))
    }

    @Test("改名与改定投：PUT /api/fund/funds/:id，一次只带要改的那一项")
    func updatesOneThingAtATime() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/fund/funds/3", .json(try fixture("update.json")))
        let api = LiveFundAPI(client: h.api)
        try await api.updateFund(id: 3, UpdateFundInput(name: "新名字"))
        #expect(try body(try #require(h.transport.lastRequest)) == .object(["name": .string("新名字")]))
        try await api.updateFund(id: 3, UpdateFundInput(dcaAmount: 0))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/fund/funds/3")
        #expect(try body(sent) == .object(["dca_amount": .number(0)]))
        #expect(sent.urlRequest.timeoutInterval < 60)
    }

    @Test("校准：POST /api/fund/funds/:id/calibrate，份额与持有收益")
    func calibrates() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds/3/calibrate", .json(try fixture("calibrate.json")))
        try await LiveFundAPI(client: h.api).calibrate(id: 3, CalibrateInput(shares: 120.5, holdingReturn: -30))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(try body(sent) == .object(["shares": .number(120.5), "holding_return": .number(-30)]))
        #expect(sent.urlRequest.timeoutInterval < 60)
    }

    // MARK: 记交易

    @Test("记买入：POST /api/fund/funds/:id/transactions，请求体是 kind 与金额，时限 60 秒；回答里有流水与基金")
    func recordsABuy() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds/4/transactions", .json(try fixture("trade-pending.json")))
        let result = try await LiveFundAPI(client: h.api).recordTrade(
            id: 4, RecordTradeInput(kind: "buy", amount: 100.5))
        #expect(result.transaction.id == 23)
        #expect(result.transaction.status == "pending")
        #expect(result.fund.id == 1)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(try body(sent) == .object(["kind": .string("buy"), "amount": .number(100.5)]))
        #expect(sent.urlRequest.timeoutInterval == 60)
    }

    @Test("记卖出与全部卖出：份额或 all，日期填了才发")
    func recordsASell() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds/4/transactions", .json(try fixture("trade-confirmed.json")))
        let api = LiveFundAPI(client: h.api)
        _ = try await api.recordTrade(id: 4, RecordTradeInput(kind: "sell", shares: 12.5))
        #expect(
            try body(try #require(h.transport.lastRequest))
                == .object(["kind": .string("sell"), "shares": .number(12.5)]))
        _ = try await api.recordTrade(id: 4, RecordTradeInput(kind: "sell", all: true, date: "2026-12-07"))
        #expect(
            try body(try #require(h.transport.lastRequest))
                == .object(["kind": .string("sell"), "all": .bool(true), "date": .string("2026-12-07")]))
    }

    // MARK: 撤销、归档、恢复、删除

    @Test("撤销流水：DELETE /api/fund/transactions/:id，没有请求体")
    func deletesATransaction() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/fund/transactions/21", .json(try fixture("revoke.json")))
        try await LiveFundAPI(client: h.api).deleteTransaction(id: 21)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.body == nil)
    }

    @Test("归档与恢复：POST，请求体是空对象 {}（服务器按 JSON 读，不发会读不出来）")
    func archivesAndRestores() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds/9/archive", .json(try fixture("archive.json")))
        h.transport.stub("POST", "/api/fund/funds/9/restore", .json(try fixture("restore.json")))
        let api = LiveFundAPI(client: h.api)
        try await api.archive(id: 9)
        #expect(try body(try #require(h.transport.lastRequest)) == .object([:]))
        try await api.restore(id: 9)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/fund/funds/9/restore")
        #expect(try body(sent) == .object([:]))
    }

    @Test("彻底删除：DELETE /api/fund/funds/:id，回答里没有数据也算成功")
    func removes() async throws {
        let h = APIHarness()
        h.transport.stub("DELETE", "/api/fund/funds/9", .json(try fixture("remove.json")))
        try await LiveFundAPI(client: h.api).remove(id: 9)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "DELETE")
        #expect(sent.path == "/api/fund/funds/9")
        #expect(sent.body == nil)
    }

    // MARK: 失败

    @Test("写失败时抛服务器的原话，由表单写在弹层里或由页面弹提示")
    func failureCarriesTheServersWords() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/fund/funds/4/calibrate", .json(try fixture("write-error.json"), status: 500))
        do {
            try await LiveFundAPI(client: h.api).calibrate(id: 4, CalibrateInput(shares: 1, holdingReturn: 0))
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "基金服务暂时无法保存")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
