import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing
import UIKit

@testable import OneBoxDesign

@MainActor
struct RemoteImageCacheTests {
    let harness = DesignHarness()
    let cache = RemoteImageCache()
    let path = "/files/thumb/Ab1234"
    var requestPath: String { "/api\(path)" }

    /// 全透明的 4 × 4 PNG：不是空数据，系统解得出来，就够这里用了。
    private static func pngData() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { _ in }
    }

    @Test("取到的图缓存起来：第二次不再请求，拿到的是同一张")
    func cachesLoadedImage() async {
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        let first = await cache.image(at: path, using: harness.api)
        let second = await cache.image(at: path, using: harness.api)
        #expect(first != nil)
        #expect(first === second)
        #expect(harness.transport.requests("GET", requestPath).count == 1)
    }

    @Test("请求带着凭据（走 APIClient，不是裸的 URLSession）")
    func sendsCredentials() async {
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        _ = await cache.image(at: path, using: harness.api)
        let request = harness.transport.lastRequest
        #expect(request?.header("X-Gate-Token") != nil)
        #expect(request?.header("Authorization") == "Bearer t")
    }

    @Test("同时来了两个要同一张图的：只发一次请求，两边都拿到")
    func concurrentLoadsShareOneRequest() async {
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        async let first = cache.image(at: path, using: harness.api)
        async let second = cache.image(at: path, using: harness.api)
        let (a, b) = await (first, second)
        #expect(a != nil)
        #expect(a === b)
        #expect(harness.transport.requests("GET", requestPath).count == 1)
    }

    @Test("不同的路径是不同的图，各取各的")
    func differentPathsAreDifferentImages() async {
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        harness.transport.stub("GET", "/api/files/thumb/Zz9999", .bytes(Self.pngData(), contentType: "image/png"))
        let a = await cache.image(at: path, using: harness.api)
        let b = await cache.image(at: "/files/thumb/Zz9999", using: harness.api)
        #expect(a !== b)
        #expect(harness.transport.sent.count == 2)
    }

    @Test("查询串决定内容：同一路径、不同查询串是不同的图，相同的查询串只取一次，参数原样发给服务器")
    func queryDistinguishesImages() async throws {
        let mapPath = "/weizhang/geo/map"
        harness.transport.stub("GET", "/api" + mapPath, .bytes(Self.pngData(), contentType: "image/png"))
        let near = [URLQueryItem(name: "zoom", value: "17"), URLQueryItem(name: "lat", value: "22.5402")]
        let far = [URLQueryItem(name: "zoom", value: "12"), URLQueryItem(name: "lat", value: "22.5402")]

        let first = await cache.image(at: mapPath, query: near, using: harness.api)
        let again = await cache.image(at: mapPath, query: near, using: harness.api)
        let other = await cache.image(at: mapPath, query: far, using: harness.api)

        #expect(first != nil)
        #expect(first === again)
        #expect(other !== first)
        let sent = harness.transport.requests("GET", "/api" + mapPath)
        #expect(sent.count == 2)
        #expect(sent.first?.query == "zoom=17&lat=22.5402")
        #expect(sent.last?.query == "zoom=12&lat=22.5402")
    }

    @Test("取失败返回 nil，而且不记住失败：下一次还会再试")
    func failureIsNotCached() async {
        harness.transport.stub("GET", requestPath, .apiFailure(status: 404, message: "接口不存在"))
        #expect(await cache.image(at: path, using: harness.api) == nil)

        harness.transport.restub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        #expect(await cache.image(at: path, using: harness.api) != nil)
        #expect(harness.transport.requests("GET", requestPath).count == 2)
    }

    @Test("拿到的不是图片就当失败，也不缓存")
    func undecodableDataIsFailure() async {
        harness.transport.stub("GET", requestPath, .bytes(Data("not an image".utf8), contentType: "image/png"))
        #expect(await cache.image(at: path, using: harness.api) == nil)
        #expect(await cache.image(at: path, using: harness.api) == nil)
        #expect(harness.transport.requests("GET", requestPath).count == 2)
    }

    @Test("cached 只看内存：取到之前是 nil、不发请求，取到之后就是同一张；查询串不同是不同的图")
    func cachedReadsMemoryOnly() async {
        let query = [URLQueryItem(name: "v", value: "3")]
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        #expect(cache.cached(at: path, query: query) == nil)
        #expect(harness.transport.sent.isEmpty)

        let loaded = await cache.image(at: path, query: query, using: harness.api)
        #expect(loaded != nil)
        #expect(cache.cached(at: path, query: query) === loaded)
        #expect(cache.cached(at: path) == nil)
        #expect(cache.cached(at: path, query: [URLQueryItem(name: "v", value: "4")]) == nil)
    }

    @Test("clear 之后重新取：换人登录时不能留着上一个人的图")
    func clearForgetsEverything() async {
        harness.transport.stub("GET", requestPath, .bytes(Self.pngData(), contentType: "image/png"))
        _ = await cache.image(at: path, using: harness.api)
        cache.clear()
        _ = await cache.image(at: path, using: harness.api)
        #expect(harness.transport.requests("GET", requestPath).count == 2)
    }
}
