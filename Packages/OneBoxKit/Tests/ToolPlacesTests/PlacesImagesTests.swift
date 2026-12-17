import Foundation
import OneBoxDesign
import OneBoxTestSupport
import Testing
import UIKit

@testable import ToolPlaces

/// 取图的入口：路径、修订号、缓存与「打开详情前备图」的次序；图用仓库里的夹具（合成的小 PNG）。
@MainActor
struct PlacesImagesTests {
    private let harness = APIHarness()
    private let cache = RemoteImageCache()

    private var images: PlacesImages { PlacesImages(api: harness.api, cache: cache) }

    private func photo() throws -> MediaItem { try #require(Fixed.library().item(id: "101")) }
    private func video() throws -> MediaItem { try #require(Fixed.library().item(id: "103")) }

    private func stubImage(_ path: String) throws {
        harness.transport.stub("GET", path, .bytes(try Fixture.data("places/p101.png"), contentType: "image/png"))
    }

    @Test("缩略图：GET /api/places/media/<编号>/thumb?v=<修订号>，取到之后同步也读得到")
    func thumbIsFetchedThenCached() async throws {
        let item = try photo()
        try stubImage("/api/places/media/101/thumb")
        #expect(images.cachedThumb(item) == nil)
        let image = await images.thumb(item)
        #expect(image != nil)
        #expect(images.cachedThumb(item) != nil)
        let sent = try #require(harness.transport.lastRequest)
        #expect(sent.path == "/api/places/media/101/thumb")
        #expect(sent.query == "v=1")
        _ = await images.thumb(item)
        #expect(harness.transport.requests("GET", "/api/places/media/101/thumb").count == 1)
    }

    @Test("修订号变了就是另一张图：库里换了文件，不会拿到旧缓存")
    func revisionIsPartOfTheKey() async throws {
        let item = try photo()
        try stubImage("/api/places/media/101/thumb")
        _ = await images.thumb(item)
        let renewed = MediaItem(
            id: item.id, placeID: item.placeID, kind: item.kind, takenAt: item.takenAt, year: item.year,
            month: item.month, aspect: item.aspect, revision: 2)
        #expect(images.cachedThumb(renewed) == nil)
    }

    @Test("照片的大图是 /file（展示图）；详情里先用缩略图，大图到了再换")
    func photoFullImage() async throws {
        let item = try photo()
        try stubImage("/api/places/media/101/thumb")
        try stubImage("/api/places/media/101/file")
        _ = await images.thumb(item)
        #expect(images.cachedFull(item) == nil)
        #expect(images.bestCached(item) === images.cachedThumb(item))
        _ = await images.full(item)
        #expect(images.cachedFull(item) != nil)
        #expect(images.bestCached(item) === images.cachedFull(item))
        #expect(harness.transport.requests("GET", "/api/places/media/101/file").count == 1)
    }

    @Test("视频的 /file 是 MP4 不是图：它的「大图」永远是缩略图，一次也不去下视频")
    func videoNeverFetchesTheFileAsAnImage() async throws {
        let item = try video()
        try stubImage("/api/places/media/103/thumb")
        let cover = await images.full(item)
        #expect(cover != nil)
        #expect(images.cachedFull(item) == nil)
        #expect(images.bestCached(item) != nil)
        #expect(harness.transport.requests("GET", "/api/places/media/103/file").isEmpty)
        #expect(harness.transport.unstubbed.isEmpty)
    }

    @Test("取不到时是 nil，不记住失败：下次再取还会再试")
    func failuresAreNotRemembered() async throws {
        let item = try photo()
        harness.transport.stub("GET", "/api/places/media/101/thumb", .failure(URLError(.notConnectedToInternet)))
        #expect(await images.thumb(item) == nil)
        harness.transport.restub(
            "GET", "/api/places/media/101/thumb",
            .bytes(try Fixture.data("places/p101.png"), contentType: "image/png"))
        #expect(await images.thumb(item) != nil)
    }

    @Test("不是图片的响应也是 nil")
    func notAnImage() async throws {
        let item = try photo()
        harness.transport.stub(
            "GET", "/api/places/media/101/thumb", .bytes(Data([0, 1, 2, 3]), contentType: "image/webp"))
        #expect(await images.thumb(item) == nil)
        #expect(images.cachedThumb(item) == nil)
    }

    @Test("打开详情前备图：大图已在缓存里就立刻返回，不再发请求")
    func prepareReturnsImmediatelyWhenCached() async throws {
        let item = try photo()
        try stubImage("/api/places/media/101/file")
        _ = await images.full(item)
        await images.prepare(item, grace: .seconds(5))
        #expect(harness.transport.requests("GET", "/api/places/media/101/file").count == 1)
    }

    @Test("打开详情前备图：来得及就等到大图到；视频不用备，什么也不发")
    func prepareWaitsForAFastImage() async throws {
        let item = try photo()
        try stubImage("/api/places/media/101/file")
        await images.prepare(item, grace: .seconds(5))
        #expect(images.cachedFull(item) != nil)

        await images.prepare(try video(), grace: .seconds(5))
        #expect(harness.transport.requests("GET", "/api/places/media/103/file").isEmpty)
    }

    @Test("打开详情前备图：等得太久（超过宽限）就不再等，详情页先用缩略图起飞")
    func prepareGivesUpAfterTheGrace() async throws {
        let item = try photo()
        harness.transport.stub("GET", "/api/places/media/101/file", .failure(URLError(.timedOut)))
        await images.prepare(item, grace: .milliseconds(30))
        #expect(images.cachedFull(item) == nil)
    }
}
