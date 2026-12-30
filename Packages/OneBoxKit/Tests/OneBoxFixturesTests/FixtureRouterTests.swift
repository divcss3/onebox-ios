import Foundation
import OneBoxTestSupport
import Testing

@testable import OneBoxFixtures

@Suite("FixtureRouter：回放夹具文件")
struct FixtureRouterTests {
    private func makeRouter(
        _ routes: String, files: [String: String] = [:], scenario: String? = nil
    ) throws -> (FixtureRouter, FixtureDirectory) {
        var all = files
        all["routes.json"] = #"{"routes":[\#(routes)]}"#
        let directory = try FixtureDirectory.make(all)
        return (try FixtureRouter(root: directory.url, scenario: scenario), directory)
    }

    @Test("命中的路由回它的文件、状态码与延迟")
    func repliesWithTheFile() throws {
        let (router, directory) = try makeRouter(
            #"{"method":"GET","path":"/api/a","file":"a.json","status":202,"delay_ms":40}"#,
            files: ["a.json": #"{"code":0}"#])
        defer { directory.remove() }

        #expect(
            router.reply(method: "GET", path: "/api/a")
                == .body(
                    status: 202, data: Data(#"{"code":0}"#.utf8), contentType: "application/json",
                    delay: .milliseconds(40)))
    }

    @Test("视频夹具按文件后缀报 video/mp4，别的仍按 JSON")
    func videoContentTypeFollowsTheFileExtension() throws {
        let (router, directory) = try makeRouter(
            """
            {"method":"GET","path":"/api/v.mp4","file":"v.mp4"},
            {"method":"GET","path":"/api/a.json","file":"a.json"}
            """,
            files: ["v.mp4": "MP4", "a.json": "{}"])
        defer { directory.remove() }

        #expect(
            router.reply(method: "GET", path: "/api/v.mp4")
                == .body(status: 200, data: Data("MP4".utf8), contentType: "video/mp4", delay: .zero))
        #expect(
            router.reply(method: "GET", path: "/api/a.json")
                == .body(status: 200, data: Data("{}".utf8), contentType: "application/json", delay: .zero))
    }

    @Test("没有路由命中就回 404 失败信封，格式与真服务器一致")
    func unmatchedRequestsGetTheNotFoundEnvelope() throws {
        let (router, directory) = try makeRouter(
            #"{"method":"GET","path":"/api/a","file":"a.json"}"#, files: ["a.json": "{}"])
        defer { directory.remove() }

        guard case .body(let status, let data, _, _) = router.reply(method: "GET", path: "/api/missing") else {
            Issue.record("本该是一次性响应")
            return
        }
        #expect(status == 404)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["code"] as? Int == 404)
        #expect(object["message"] as? String == "接口不存在")
    }

    @Test("路由表引用了不存在的文件时在装配时就明确报错，说出是哪条路由与哪个文件")
    func missingFilesFailAtAssembly() throws {
        let directory = try FixtureDirectory.make([
            "routes.json": #"{"routes":[{"method":"GET","path":"/api/a","file":"nowhere.json"}]}"#
        ])
        defer { directory.remove() }

        let error = #expect(throws: FixtureError.self) { try FixtureRouter(root: directory.url) }

        #expect(error == .missingFile(route: "GET /api/a", file: "nowhere.json"))
    }

    @Test("夹具目录里没有路由表也是明确的错误")
    func missingTableFails() throws {
        let directory = try FixtureDirectory.make(["other.json": "{}"])
        defer { directory.remove() }

        #expect(throws: FixtureError.self) { try FixtureRouter(root: directory.url) }
    }

    @Test(".sse 文件按空行切成帧，每帧补回结尾的空行，换行统一；注释行也算一帧")
    func splitsServerSentEventsIntoFrames() throws {
        let sse = "data: {\"n\":1}\r\n\r\n: ping\n\ndata: {\"n\":2}\n\n\n"
        let (router, directory) = try makeRouter(
            #"{"method":"GET","path":"/api/stream","file":"s.sse"}"#, files: ["s.sse": sse])
        defer { directory.remove() }

        guard case .frames(let status, let frames, _) = router.reply(method: "GET", path: "/api/stream") else {
            Issue.record("本该是事件流")
            return
        }
        #expect(status == 200)
        #expect(
            frames.map { String(decoding: $0, as: UTF8.self) } == [
                "data: {\"n\":1}\n\n", ": ping\n\n", "data: {\"n\":2}\n\n",
            ])
    }

    @Test("场景覆盖生效：同一个请求在场景下回另一个文件")
    func scenarioOverridesTheReply() throws {
        let routes = """
            {"method":"GET","path":"/api/list","file":"list.json"},
            {"method":"GET","path":"/api/list","file":"empty.json","scenario":"empty"}
            """
        let files = ["list.json": "LIST", "empty.json": "EMPTY"]
        let (plain, directory) = try makeRouter(routes, files: files)
        defer { directory.remove() }
        let scenic = try FixtureRouter(root: directory.url, scenario: "empty")

        #expect(
            plain.reply(method: "GET", path: "/api/list")
                == .body(status: 200, data: Data("LIST".utf8), contentType: "application/json", delay: .zero))
        #expect(
            scenic.reply(method: "GET", path: "/api/list")
                == .body(status: 200, data: Data("EMPTY".utf8), contentType: "application/json", delay: .zero))
    }

    @Test("请求的头与体交给路由表判断：同一条路径按它们回不同的文件，状态码也跟着路由走")
    func theRequestsHeadersAndBodyChooseTheReply() throws {
        let (router, directory) = try makeRouter(
            """
            {"method":"POST","path":"/api/gate/knock","when":{"body_contains":"RIGHT"},"file":"knock.json"},
            {"method":"POST","path":"/api/gate/knock","status":404,"file":"empty.txt"}
            """,
            files: ["knock.json": #"{"gate_token":"T"}"#, "empty.txt": ""])
        defer { directory.remove() }

        #expect(
            router.reply(method: "POST", path: "/api/gate/knock", headers: [:], body: Data(#"{"secret":"RIGHT"}"#.utf8))
                == .body(
                    status: 200, data: Data(#"{"gate_token":"T"}"#.utf8), contentType: "application/json", delay: .zero)
        )
        #expect(
            router.reply(method: "POST", path: "/api/gate/knock", headers: [:], body: Data(#"{"secret":"WRONG"}"#.utf8))
                == .body(status: 404, data: Data(), contentType: "application/json", delay: .zero))
    }

    @Test("failure 路由回失败，不读文件")
    func failureReplies() throws {
        let (router, directory) = try makeRouter(
            #"{"method":"*","path":"/*","failure":"timeout","scenario":"unreachable","delay_ms":5}"#,
            files: [:], scenario: "unreachable")
        defer { directory.remove() }

        #expect(router.reply(method: "POST", path: "/api/auth/login") == .failure(.timedOut, delay: .milliseconds(5)))
    }

    @Test("仓库里真实的 Fixtures/routes.json 能装配：每条路由合法、引用的文件都在")
    func theRealFixturesAssemble() throws {
        _ = try FixtureRouter(root: try Fixture.root())
    }
}
