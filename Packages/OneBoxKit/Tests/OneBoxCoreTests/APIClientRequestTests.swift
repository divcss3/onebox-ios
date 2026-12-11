import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

// 假令牌：形状与真的一样，值一眼看得出是假的（门禁令牌是「10 位过期秒数.64 位十六进制」）。
private let fakeGateToken = "4102444800." + String(repeating: "0", count: 64)
private let fakeSessionToken = "FixtureSession_0000000001"

@Suite("APIClient：请求")
struct APIClientRequestTests {
    @Test("解开信封把 data 解码成模型；请求是 GET，指向 /api 下的路径，只要 JSON")
    func unwrapsTheEnvelopeAndDecodesTheData() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok(["id": 7, "display_name": "甲"]))

        let item: Item = try await h.api.get("/items")

        #expect(item == Item(id: 7, displayName: "甲"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.url?.absoluteString == "https://box.example.test/api/items")
        #expect(sent.header("Accept") == "application/json")
    }

    @Test("带着当时的门禁令牌与会话令牌：门禁令牌放 X-Gate-Token，会话令牌放 Bearer")
    func sendsBothTokens() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items") as Empty

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.header("X-Gate-Token") == fakeGateToken)
        #expect(sent.header("Authorization") == "Bearer \(fakeSessionToken)")
    }

    @Test("没有令牌就不带这两个头，而不是带一个空的")
    func omitsMissingTokens() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items") as Empty

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.header("X-Gate-Token") == nil)
        #expect(sent.header("Authorization") == nil)
    }

    @Test("凭据每次请求前现读：登录或退出之后，下一个请求立刻换用新的")
    func readsCredentialsFreshForEachRequest() async throws {
        let h = APIHarness(gateToken: fakeGateToken)
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items") as Empty
        h.credentials.setSessionToken(fakeSessionToken)
        _ = try await h.api.get("/items") as Empty
        h.credentials.setSessionToken(nil)
        _ = try await h.api.get("/items") as Empty

        let authorizations = h.transport.sent.map { $0.header("Authorization") }
        #expect(authorizations == [nil, "Bearer \(fakeSessionToken)", nil])
    }

    @Test("不处理 Cookie、不走 URL 缓存：身份只靠请求头，响应每次都取最新的")
    func neverTouchesCookiesOrTheCache() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items") as Empty

        let sent = try #require(h.transport.lastRequest).urlRequest
        #expect(!sent.httpShouldHandleCookies)
        #expect(sent.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test("家里内网口的 http 地址与端口照样拼对")
    func keepsSchemeHostAndPort() async throws {
        let h = APIHarness(baseURL: "http://192.0.2.7:18080")
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items") as Empty

        #expect(h.transport.lastRequest?.url?.absoluteString == "http://192.0.2.7:18080/api/items")
    }

    @Test("查询参数逐个编码：空格、加号、与号、等号与中文都不会弄乱")
    func encodesQueryItemsOneByOne() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/search", .ok())

        _ =
            try await h.api.get(
                "/search",
                query: [URLQueryItem(name: "q", value: "a+b c&d=e"), URLQueryItem(name: "名称", value: "甲")]) as Empty

        #expect(h.transport.lastRequest?.query == "q=a%2Bb%20c%26d%3De&%E5%90%8D%E7%A7%B0=%E7%94%B2")
    }

    @Test("没有查询参数时 URL 里没有问号")
    func noQueryMeansNoQuestionMark() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items", query: []) as Empty

        #expect(h.transport.lastRequest?.url?.absoluteString.contains("?") == false)
    }

    @Test("用户给的名字先用 URLEncoding 编码再拼进路径，斜杠与空格不会改变路径的意思")
    func pathSegmentsEncodedByTheCaller() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/files/a%20b%2Fc.txt", .ok())

        _ = try await h.api.get("/files/" + URLEncoding.encode("a b/c.txt")) as Empty

        #expect(h.transport.lastRequest?.path == "/api/files/a%20b%2Fc.txt")
    }

    @Test("POST 与 PUT 带 JSON 体与它的类型，键按字母序、斜杠不转义")
    func sendsAJSONBodyOnPostAndPut() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/items", .ok())
        h.transport.stub("PUT", "/api/items/1", .ok())

        try await h.api.post("/items", body: .json(Item(id: 1, displayName: "x")))
        let posted = try #require(h.transport.lastRequest)
        #expect(posted.method == "POST")
        #expect(posted.bodyText == #"{"display_name":"x","id":1}"#)
        #expect(posted.header("Content-Type") == "application/json")

        try await h.api.put("/items/1", body: .json(["path": "a/b"]))
        let put = try #require(h.transport.lastRequest)
        #expect(put.method == "PUT")
        #expect(put.bodyText == #"{"path":"a/b"}"#)
    }

    @Test("多段表单：带上含分隔串的类型头，体按 CRLF 拼好；Accept 仍在")
    func sendsMultipartWithItsOwnBoundary() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .ok())
        var form = MultipartForm(boundary: "TestBoundary")
        form.append(name: "note", value: "你好")
        form.append(name: "file", filename: "a.txt", contentType: "text/plain", data: Data("hello".utf8))

        try await h.api.post("/files", body: .multipart(form))

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.header("Content-Type") == "multipart/form-data; boundary=TestBoundary")
        #expect(sent.header("Accept") == "application/json")
        let expected =
            "--TestBoundary\r\nContent-Disposition: form-data; name=\"note\"\r\n\r\n你好\r\n"
            + "--TestBoundary\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.txt\"\r\n"
            + "Content-Type: text/plain\r\n\r\nhello\r\n--TestBoundary--\r\n"
        #expect(sent.bodyText == expected)
    }

    @Test("表单字段名与文件名里的引号与换行会被转义，不会截断头")
    func multipartEscapesQuotesAndLineBreaks() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/files", .ok())
        var form = MultipartForm(boundary: "B")
        form.append(name: "f", filename: "a\"b\r\nc.txt", contentType: "text/plain", data: Data())

        try await h.api.post("/files", body: .multipart(form))

        #expect(h.transport.lastRequest?.bodyText?.contains(#"filename="a%22b%0D%0Ac.txt""#) == true)
    }

    @Test("每个表单默认有自己的分隔串")
    func eachFormGetsItsOwnBoundary() {
        #expect(MultipartForm().boundary != MultipartForm().boundary)
    }

    @Test("二进制体原样发送，用它自己的类型；没有类型就按字节流")
    func sendsBytesAsTheyAre() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/recognize/frame", .ok())
        h.transport.stub("PUT", "/api/uploads/x/chunks/0", .ok())

        try await h.api.post("/recognize/frame", body: .bytes(Data("jpeg".utf8), contentType: "image/jpeg"))
        let image = try #require(h.transport.lastRequest)
        #expect(image.body == Data("jpeg".utf8))
        #expect(image.header("Content-Type") == "image/jpeg")

        try await h.api.put("/uploads/x/chunks/0", body: .bytes(Data("bytes".utf8)))
        let chunk = try #require(h.transport.lastRequest)
        #expect(chunk.body == Data("bytes".utf8))
        #expect(chunk.header("Content-Type") == "application/octet-stream")
    }

    @Test("没有东西要发时，既没有体也没有类型头")
    func sendsNoBodyAndNoContentTypeWhenThereIsNothing() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/auth/logout", .ok())
        h.transport.stub("DELETE", "/api/items/1", .ok())

        try await h.api.post("/auth/logout")
        let post = try #require(h.transport.lastRequest)
        #expect(post.body == nil)
        #expect(post.header("Content-Type") == nil)

        try await h.api.delete("/items/1")
        let delete = try #require(h.transport.lastRequest)
        #expect(delete.method == "DELETE")
        #expect(delete.body == nil)
        #expect(delete.header("Content-Type") == nil)
    }

    @Test("data 是 null 的成功响应：解码成 Empty，或解码成可选类型得到 nil")
    func aNullDataDecodesAsEmptyOrNil() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/x", .ok(.null))

        let empty: Empty = try await h.api.post("/x")
        let optional: Item? = try await h.api.post("/x")

        #expect(empty == Empty())
        #expect(optional == nil)
    }

    @Test("信封里没有 data 这一项，也当成 null 处理")
    func aMissingDataKeyCountsAsNull() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/x", .json(#"{"code":0,"message":"ok"}"#))

        let empty: Empty = try await h.api.post("/x")

        #expect(empty == Empty())
    }

    @Test("下载二进制：带凭据取字节，不要求 JSON")
    func downloadsRawBytesWithCredentials() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("GET", "/api/files/a.png", .bytes(Data([1, 2, 3]), contentType: "image/png"))

        let bytes = try await h.api.download("/files/a.png")

        #expect(bytes == Data([1, 2, 3]))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.header("Accept") == "*/*")
        #expect(sent.header("X-Gate-Token") == fakeGateToken)
        #expect(sent.header("Authorization") == "Bearer \(fakeSessionToken)")
    }

    @Test("下载失败时读出服务器信封里的话，和普通请求一样")
    func downloadFailuresReadTheEnvelope() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/files/gone.png", .apiFailure(status: 404, message: "文件不存在"))

        let error = await failureOf { try await h.api.download("/files/gone.png") }

        #expect(error.status == 404)
        #expect(error.message == "文件不存在")
    }

    @Test("outsideAPI 的请求落在服务器根上而不是 /api 下，仍带着令牌；日志记的是真实路径")
    func outsideAPIRequestsLandOnTheServerRoot() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("GET", "/healthz", .ok(["status": "ok", "version": "V26.12.1"]))

        let health: HealthReply = try await h.api.get("/healthz", options: RequestOptions(outsideAPI: true))

        #expect(health.version == "V26.12.1")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.url?.absoluteString == "https://box.example.test/healthz")
        #expect(sent.header("X-Gate-Token") == fakeGateToken)
        #expect(h.log.entries.last?.path == "/healthz")
    }

    @Test("没有 outsideAPI 的请求仍落在 /api 下：这个开关不是默认行为")
    func requestsStayUnderAPIByDefault() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/healthz", .ok(["version": "x"]))

        let _: HealthReply = try await h.api.get("/healthz")

        #expect(h.transport.lastRequest?.path == "/api/healthz")
    }
}

private struct HealthReply: Decodable, Sendable {
    let version: String
}
