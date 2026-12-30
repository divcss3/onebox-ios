import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxFixtures
import OneBoxTestSupport
import Testing
import UIKit

@testable import ToolPlaces

/// 用仓库里真实的 `Fixtures/` 配真的接口层与页面模型走一遍：界面测试与夹具模式的 App 都靠这份夹具扮演服务器，
/// 它回话不对，界面测试就是在测一个不存在的服务器。请求只发给夹具传输，不连任何服务器。
@MainActor
struct PlacesFixtureTests {
    private func makeModel(scenario: String? = nil, autoplaysVideo: Bool = false) throws -> PlacesModel {
        let router = try FixtureRouter(root: try Fixture.root(), scenario: scenario)
        let clock = ManualClock()
        let client = APIClient(
            baseURL: URL(string: "https://box.example.test")!,
            transport: FixtureTransport(router: router, clock: clock), credentials: StubCredentials(), clock: clock,
            log: RecordingRequestLog())
        return PlacesModel(
            api: LivePlacesAPI(client: client), images: PlacesImages(api: client, cache: RemoteImageCache()),
            owner: Rig.owner, favorites: MemoryFavoritesStore(), now: { Fixed.now }, clock: clock, toasts: nil,
            autoplaysVideo: autoplaysVideo)
    }

    @Test("读到整座库：3 个地点、13 个条目，年份排得出来")
    func readsTheLibrary() async throws {
        let model = try makeModel()
        await model.reload()
        let library = model.library
        #expect(library.items.count == 13)
        #expect(library.places.map(\.title) == ["示例公园 (南山区)", "示例码头 (滨海区)", "示例山顶 (龙岗区)"])
        #expect(PlacesYears.years(of: library.items) == [2026, 2025])
        #expect(library.items.filter(\.kind.isVideo).map(\.id) == ["103", "106", "112"])
    }

    @Test("用一句话搜画面：命中的条目留下，视频带着命中的时间段")
    func searchByPicture() async throws {
        let model = try makeModel()
        await model.reload()
        model.setQuery("dock")
        await model.runSearch()
        #expect(model.searchPhase == .idle)
        #expect(model.matchingItems.map(\.id) == ["104", "105", "106"])
        let video = try #require(model.item(id: "106"))
        #expect(
            model.ranges(for: video) == [
                MatchRange(start: 2, end: 5, score: 0.38), MatchRange(start: 8, end: 10.5, score: 0.33),
            ])
        let photo = try #require(model.item(id: "104"))
        #expect(model.ranges(for: photo).isEmpty)
    }

    @Test("搜不到：结果为空，页面给出「没有找到」；不是搜索失败")
    func searchFindsNothing() async throws {
        let model = try makeModel()
        await model.reload()
        model.setQuery("something else")
        await model.runSearch()
        #expect(model.searchPhase == .idle)
        #expect(model.matchingItems.isEmpty)
        #expect(model.resultsGroup == nil)
    }

    @Test("模型没起来：搜索失败带着服务器的原话，库本身照常可看")
    func searchUnavailable() async throws {
        let model = try makeModel(scenario: "places-search-unavailable")
        await model.reload()
        model.setQuery("dock")
        await model.runSearch()
        #expect(model.searchPhase == .failed("连不上 llama-server：模型还没有启动"))
        #expect(model.library.items.count == 13)
    }

    @Test("读库失败：进入失败态并带着服务器的话；空库是读到了、只是没有条目")
    func failureAndEmptyScenarios() async throws {
        let failing = try makeModel(scenario: "places-failed")
        await failing.reload()
        #expect(failing.state.failureMessage == "影像库暂时读不到")

        let empty = try makeModel(scenario: "places-empty")
        await empty.reload()
        #expect(empty.state.value != nil)
        #expect(empty.library.items.isEmpty)
    }

    @Test("缩略图与照片的展示图取得到、是图；视频的封面也是缩略图")
    func imagesDecode() async throws {
        let model = try makeModel()
        await model.reload()
        let images = try #require(model.images)
        let landscape = try #require(model.item(id: "101"))
        let portrait = try #require(model.item(id: "102"))
        let video = try #require(model.item(id: "103"))

        let thumb = try #require(await images.thumb(landscape))
        #expect(thumb.size.width > thumb.size.height)
        let tall = try #require(await images.full(portrait))
        #expect(tall.size.width < tall.size.height)
        let cover = try #require(await images.full(video))
        #expect(cover.size.width > cover.size.height)
        #expect(images.cachedFull(video) == nil)
        #expect(images.cachedThumb(landscape) === thumb)
    }

    @Test("视频边下边播：经夹具的分段响应读到真正的 MP4，不用整段下载就能播")
    func videoStreamsFromTheFixtureServer() async throws {
        let model = try makeModel()
        await model.reload()
        let video = try #require(model.item(id: "103"))
        let player = model.makeVideoPlayer(for: video)
        #expect(await eventually(timeout: .seconds(10)) { player.ready }, "等加载器读到长度")
        #expect(abs(player.length - 12) < 0.2)
        #expect(player.failure.isEmpty)
    }

    @Test("详情的 EXIF：机身、镜头与长曝光的夜景各有读数；读不出来的整段都没有")
    func exifReadings() async throws {
        let model = try makeModel()
        await model.reload()
        let phone = try await model.info(for: try #require(model.item(id: "101")))
        #expect(phone.camera == "Apple iPhone 16 Pro Max")
        #expect(phone.format == "HEIC")
        #expect(PlacesFormat.parameters(phone).map(\.text) == ["ISO 80", "24 mm", "0 ev", "ƒ1.8", "1/120 s"])
        let night = try await model.info(for: try #require(model.item(id: "107")))
        #expect(night.isLongExposure)
        let bare = try await model.info(for: try #require(model.item(id: "110")))
        #expect(PlacesFormat.parameters(bare).isEmpty)
    }

    @Test("读 EXIF 失败：抛出服务器的话，页面显示它与「重试」")
    func exifFailure() async throws {
        let model = try makeModel(scenario: "places-info-failed")
        await model.reload()
        let item = try #require(model.item(id: "101"))
        do {
            _ = try await model.info(for: item)
            Issue.record("本该抛出服务器的错误")
        } catch {
            #expect(describeError(error) == "原件的信息读不出来")
        }
    }

    @Test("视频失败：服务器的话成为播放器的失败原因")
    func videoFailure() async throws {
        let model = try makeModel(scenario: "places-video-failed")
        await model.reload()
        let item = try #require(model.item(id: "103"))
        let player = model.makeVideoPlayer(for: item)
        #expect(await eventually { !player.failure.isEmpty }, "等加载器读到服务器的 404")
        #expect(player.failure == "这段视频不存在")
        #expect(!player.ready)
    }
}
