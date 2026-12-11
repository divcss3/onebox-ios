import Foundation
import Testing

@testable import OneBoxFixtures

private func table(_ routes: String) throws -> RouteTable {
    try RouteTable(data: Data(#"{"routes":[\#(routes)]}"#.utf8))
}

@Suite("RouteTable：解析与匹配")
struct RouteTableTests {
    @Test("方法、路径、文件、状态码与延迟都读出来；状态码缺省 200，延迟缺省 0，方法不分大小写")
    func parsesEveryField() throws {
        let t = try table(
            """
            {"method":"get","path":"/api/a","file":"a.json"},
            {"method":"POST","path":"/api/b","file":"b.json","status":201,"delay_ms":250}
            """)

        #expect(t.routes.count == 2)
        #expect(t.routes[0].method == "GET")
        #expect(t.routes[0].status == 200)
        #expect(t.routes[0].delay == .zero)
        #expect(t.routes[1].status == 201)
        #expect(t.routes[1].delay == .milliseconds(250))
        #expect(t.routes[1].file == "b.json")
    }

    @Test(":name 恰好匹配一段，不多不少")
    func parameterMatchesExactlyOneSegment() throws {
        let t = try table(#"{"method":"GET","path":"/api/files/:name","file":"f.json"}"#)

        #expect(t.match(method: "GET", path: "/api/files/a.png") != nil)
        #expect(t.match(method: "GET", path: "/api/files") == nil)
        #expect(t.match(method: "GET", path: "/api/files/a/b") == nil)
    }

    @Test("* 匹配剩下的所有段，含零段")
    func restMatchesEverythingThatRemains() throws {
        let t = try table(#"{"method":"GET","path":"/api/files/*","file":"f.json"}"#)

        #expect(t.match(method: "GET", path: "/api/files") != nil)
        #expect(t.match(method: "GET", path: "/api/files/a/b/c.png") != nil)
        #expect(t.match(method: "GET", path: "/api/other") == nil)
    }

    @Test("* 前面的 :name 也要有一段：缺了它，* 不能替它凑数")
    func restDoesNotStandInForAMissingParameter() throws {
        let t = try table(#"{"method":"GET","path":"/api/files/:name/*","file":"f.json"}"#)

        #expect(t.match(method: "GET", path: "/api/files") == nil)
        #expect(t.match(method: "GET", path: "/api/files/a") != nil)
        #expect(t.match(method: "GET", path: "/api/files/a/b/c") != nil)
    }

    @Test("同一路径可以按方法分开回；方法写 * 匹配任意方法")
    func methodsAreMatchedSeparately() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/x","file":"get.json"},
            {"method":"POST","path":"/api/x","file":"post.json"},
            {"method":"*","path":"/api/any","file":"any.json"}
            """)

        #expect(t.match(method: "GET", path: "/api/x")?.file == "get.json")
        #expect(t.match(method: "POST", path: "/api/x")?.file == "post.json")
        #expect(t.match(method: "DELETE", path: "/api/x") == nil)
        #expect(t.match(method: "PUT", path: "/api/any")?.file == "any.json")
    }

    @Test("同一组里写在前面的先匹配：具体路径要写在带参数的前面")
    func earlierRoutesWin() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/files/special","file":"special.json"},
            {"method":"GET","path":"/api/files/:name","file":"any.json"}
            """)

        #expect(t.match(method: "GET", path: "/api/files/special")?.file == "special.json")
        #expect(t.match(method: "GET", path: "/api/files/other")?.file == "any.json")
    }

    @Test("场景覆盖优先：给了场景，该场景的路由先于没有场景的；场景不对的路由不生效")
    func scenarioRoutesOverride() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/list","file":"list.json"},
            {"method":"GET","path":"/api/list","file":"empty.json","scenario":"empty"}
            """)

        #expect(t.match(method: "GET", path: "/api/list")?.file == "list.json")
        #expect(t.match(method: "GET", path: "/api/list", scenario: "empty")?.file == "empty.json")
        #expect(t.match(method: "GET", path: "/api/list", scenario: "other")?.file == "list.json")
    }

    @Test("场景里的路由没有命中某个请求时，退回没有场景的路由")
    func scenarioFallsBackToThePlainRoutes() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/a","file":"a.json"},
            {"method":"GET","path":"/api/b","file":"b-error.json","scenario":"error"}
            """)

        #expect(t.match(method: "GET", path: "/api/a", scenario: "error")?.file == "a.json")
    }

    // MARK: 条件（when）

    @Test("when.header：名字不分大小写、值逐字相等；不满足就跳过这条，落到后面的路由")
    func headerConditionsDecideWhichRouteAnswers() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/me","when":{"header":{"Authorization":"Bearer A"}},"file":"in.json"},
            {"method":"GET","path":"/api/me","file":"guest.json"}
            """)

        #expect(t.match(method: "GET", path: "/api/me", headers: ["authorization": "Bearer A"])?.file == "in.json")
        #expect(t.match(method: "GET", path: "/api/me", headers: ["AUTHORIZATION": "Bearer A"])?.file == "in.json")
        #expect(t.match(method: "GET", path: "/api/me", headers: ["Authorization": "Bearer B"])?.file == "guest.json")
        #expect(t.match(method: "GET", path: "/api/me", headers: ["Authorization": "bearer A"])?.file == "guest.json")
        #expect(t.match(method: "GET", path: "/api/me")?.file == "guest.json")
    }

    @Test("when.query_contains：查询串里要有这段文字；没有查询串就不满足")
    func queryConditionsDecideWhichRouteAnswers() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/files","when":{"query_contains":"before=42"},"file":"page2.json"},
            {"method":"GET","path":"/api/files","file":"page1.json"}
            """)

        #expect(t.match(method: "GET", path: "/api/files", query: "before=42")?.file == "page2.json")
        #expect(t.match(method: "GET", path: "/api/files", query: "before=99&x=1")?.file == "page1.json")
        #expect(t.match(method: "GET", path: "/api/files")?.file == "page1.json")
    }

    @Test("when.body_contains：请求体里要有这段文字；没有请求体就不满足")
    func bodyConditionsDecideWhichRouteAnswers() throws {
        let t = try table(
            """
            {"method":"POST","path":"/api/login","when":{"body_contains":"\\"code\\":\\"123456\\""},"file":"ok.json"},
            {"method":"POST","path":"/api/login","status":401,"file":"wrong.json"}
            """)

        let right = Data(#"{"email":"me@example.test","code":"123456"}"#.utf8)
        let wrong = Data(#"{"email":"me@example.test","code":"000000"}"#.utf8)
        #expect(t.match(method: "POST", path: "/api/login", body: right)?.file == "ok.json")
        #expect(t.match(method: "POST", path: "/api/login", body: wrong)?.file == "wrong.json")
        #expect(t.match(method: "POST", path: "/api/login")?.file == "wrong.json")
    }

    @Test("头与体两个条件写在一起要同时满足")
    func bothConditionsMustHold() throws {
        let t = try table(
            """
            {"method":"POST","path":"/api/x","when":{"header":{"X-Token":"T"},"body_contains":"yes"},"file":"hit.json"},
            {"method":"POST","path":"/api/x","file":"miss.json"}
            """)

        let yes = Data("yes".utf8)
        #expect(t.match(method: "POST", path: "/api/x", headers: ["X-Token": "T"], body: yes)?.file == "hit.json")
        #expect(t.match(method: "POST", path: "/api/x", headers: ["X-Token": "T"])?.file == "miss.json")
        #expect(t.match(method: "POST", path: "/api/x", body: yes)?.file == "miss.json")
    }

    @Test("场景里的路由条件不满足时，退回没有场景的路由，而不是回 404")
    func scenarioRoutesWithUnmetConditionsFallBack() throws {
        let t = try table(
            """
            {"method":"GET","path":"/api/me","when":{"header":{"Authorization":"Bearer A"}},"file":"in.json"},
            {"method":"GET","path":"/api/me","file":"guest.json"},
            {"method":"GET","path":"/api/me","when":{"header":{"Authorization":"Bearer A"}},"file":"limited.json","scenario":"limited"}
            """)

        let signedIn = ["Authorization": "Bearer A"]
        #expect(t.match(method: "GET", path: "/api/me", scenario: "limited", headers: signedIn)?.file == "limited.json")
        #expect(t.match(method: "GET", path: "/api/me", scenario: "limited")?.file == "guest.json")
    }

    @Test(
        "写错的条件明确报错：不认识的键、空条件、类型不对",
        arguments: [
            (#"{"method":"GET","path":"/a","file":"a","when":{"hedaer":{"A":"b"}}}"#, "不认识的条件"),
            (#"{"method":"GET","path":"/a","file":"a","when":{}}"#, "至少写一个"),
            (#"{"method":"GET","path":"/a","file":"a","when":"x"}"#, "when 要是对象"),
            (#"{"method":"GET","path":"/a","file":"a","when":{"header":["A"]}}"#, "header 要是"),
            (#"{"method":"GET","path":"/a","file":"a","when":{"header":{"A":1}}}"#, "header 要是"),
            (#"{"method":"GET","path":"/a","file":"a","when":{"body_contains":7}}"#, "body_contains 要是"),
            (#"{"method":"GET","path":"/a","file":"a","when":{"body_contains":""}}"#, "body_contains 不能是空的"),
        ])
    func rejectsBadConditions(entry: String, reason: String) throws {
        let good = #"{"method":"GET","path":"/ok","file":"ok.json"},"#
        let error = #expect(throws: FixtureError.self) { try table(good + entry) }

        let text = try #require(error).description
        #expect(text.contains("第 2 条"))
        #expect(text.contains(reason))
    }

    @Test("failure 路由没有文件，能认出超时与断网")
    func failureRoutes() throws {
        let t = try table(#"{"method":"*","path":"/*","failure":"timeout","scenario":"unreachable"}"#)

        let route = try #require(t.match(method: "GET", path: "/api/anything", scenario: "unreachable"))
        #expect(route.failure == .timeout)
        #expect(route.file == nil)
        #expect(RouteFailure.offline.urlError == .notConnectedToInternet)
    }

    @Test(
        "写错的路由表明确报错，并指出是第几条",
        arguments: [
            (#"{"method":"FETCH","path":"/a","file":"a"}"#, "不认识的方法"),
            (#"{"method":"GET","path":"a","file":"a"}"#, "路径要以 /"),
            (#"{"method":"GET","path":"/a/*/b","file":"a"}"#, "* 只能放在路径的最后"),
            (#"{"method":"GET","path":"/a/:","file":"a"}"#, "参数段缺名字"),
            (#"{"method":"GET","path":"/a"}"#, "恰好写一个"),
            (#"{"method":"GET","path":"/a","file":"a","failure":"timeout"}"#, "恰好写一个"),
            (#"{"method":"GET","path":"/a","failure":"exploded"}"#, "不认识的失败方式"),
            (#"{"method":"GET","path":"/a","file":"a","status":99}"#, "状态码不合法"),
            (#"{"method":"GET","path":"/a","file":"a","delay_ms":-1}"#, "延迟不能是负数"),
        ])
    func rejectsBadRoutes(entry: String, reason: String) throws {
        let good = #"{"method":"GET","path":"/ok","file":"ok.json"},"#
        let error = #expect(throws: FixtureError.self) { try table(good + entry) }

        let text = try #require(error).description
        #expect(text.contains("第 2 条"))
        #expect(text.contains(reason))
    }

    @Test("不是路由表的 JSON 报「读不了」")
    func rejectsGarbage() {
        #expect(throws: FixtureError.self) { try RouteTable(data: Data("not json".utf8)) }
    }
}
