import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolPlaces

/// 接口层：方法、路径、查询串与时限逐条对着后端的 `api.go`；响应用仓库里真实的夹具，界面测试与夹具模式的 App 读的是同一份。
struct PlacesAPITests {
    private func fixture(_ name: String) throws -> String {
        String(decoding: try Fixture.data("places/\(name)"), as: UTF8.self)
    }

    private func video() throws -> MediaItem {
        try #require(Fixed.library().item(id: "103"))
    }

    @Test("查询串：q 与 limit 总在；月份只在有年份时才带；类型原样")
    func searchQueryItems() {
        func rendered(_ request: PlacesSearchRequest) -> [String] {
            request.queryItems.map { "\($0.name)=\($0.value ?? "")" }
        }
        let full = PlacesSearchRequest(text: "海边", year: 2026, month: 5, kind: .photo, limit: 60)
        #expect(rendered(full) == ["q=海边", "limit=60", "year=2026", "month=5", "kind=photo"])
        let monthOnly = PlacesSearchRequest(text: "a", year: nil, month: 5, kind: nil, limit: 10)
        #expect(rendered(monthOnly) == ["q=a", "limit=10"])
        let video = PlacesSearchRequest(text: "a", year: 2025, month: nil, kind: .video, limit: 10)
        #expect(rendered(video) == ["q=a", "limit=10", "year=2025", "kind=video"])
    }

    @Test("取地点表：GET /api/places/points，时限放宽到 60 秒；夹具里的 3 个地点与 13 个条目解得出来")
    func points() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/points", .json(try fixture("points.json")))
        let wire = try await LivePlacesAPI(client: h.api).points()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/places/points")
        #expect(sent.query?.isEmpty ?? true)
        #expect(sent.urlRequest.timeoutInterval == 60)
        #expect(wire.spots.map(\.id) == ["spot-park", "spot-pier", "spot-peak"])
        #expect(wire.points.count == 13)
        #expect(wire.points.allSatisfy { $0.count == PointRow.count })
        #expect(wire.tzOffset == 28800)
        #expect(wire.pending == 0)
    }

    @Test("夹具里的地点表与测试里直接构造的小库是同一份数据")
    func fixtureMatchesTheFixedLibrary() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/points", .json(try fixture("points.json")))
        let fromFixture = PlacesLibrary(wire: try await LivePlacesAPI(client: h.api).points())
        let direct = Fixed.library()
        #expect(fromFixture.items == direct.items)
        #expect(fromFixture.places == direct.places)
    }

    @Test("地名还在排队时：没有名字的地点退回「未命名地点」，地名进度带过来")
    func pointsWhileNaming() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/points", .json(try fixture("points-naming.json")))
        let library = PlacesLibrary(wire: try await LivePlacesAPI(client: h.api).points())
        #expect(library.pending == 2)
        #expect(library.places.allSatisfy { $0.title == "未命名地点" })
        #expect(library.items.count == 13)
    }

    @Test("搜索：GET /api/places/search，把 q、limit 与筛选发给服务器；命中的视频带着时间段")
    func search() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/search", .json(try fixture("search-dock.json")))
        let wire = try await LivePlacesAPI(client: h.api).search(
            PlacesSearchRequest(text: "dock", year: 2026, month: 12, kind: .video, limit: 200))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/places/search")
        #expect(sent.query == "q=dock&limit=200&year=2026&month=12&kind=video")
        #expect(wire.total == 3)
        #expect(wire.items.map(\.id) == [104, 106, 105])
        #expect(
            wire.items[1].ranges == [
                RangeWire(start: 2, end: 5, score: 0.38), RangeWire(start: 8, end: 10.5, score: 0.33),
            ])
        #expect(wire.items[0].ranges.isEmpty)
    }

    @Test("搜索失败：服务器的原话原样抛出，状态码也留着")
    func searchFailureKeepsTheServersWords() async throws {
        let h = APIHarness()
        h.transport.stub(
            "GET", "/api/places/search", .apiFailure(status: 503, message: "连不上 llama-server：模型还没有启动"))
        do {
            _ = try await LivePlacesAPI(client: h.api).search(
                PlacesSearchRequest(text: "dock", year: nil, month: nil, kind: nil, limit: 60))
            Issue.record("本该抛出服务器的错误")
        } catch {
            #expect(describeError(error) == "连不上 llama-server：模型还没有启动")
            #expect((error as? ApiError)?.status == 503)
        }
    }

    @Test("EXIF：GET /api/places/media/<编号>/info；夹具里机身与镜头的读数整理得出来")
    func info() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/media/104/info", .json(try fixture("info-camera.json")))
        let wire = try await LivePlacesAPI(client: h.api).info(id: "104")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/places/media/104/info")
        let info = ExifInfo(wire: wire)
        #expect(info.camera == "Canon EOS R6")
        #expect(info.format == "JPG")
        #expect(info.lens == "RF24-70mm F2.8 L IS USM")
        #expect(info.aperture == 2.8)
        #expect(info.iso == 200)
        #expect(info.exposureBias == -0.7)
        #expect(info.fileSize == 8_388_608)
        #expect(PlacesFormat.resolutionLine(info) == "24 MP · 6000 × 4000 · 8.0 MB")
    }

    @Test("夜景的快门是秒数：长曝光带月亮；整段 EXIF 都没写的只剩格式与大小")
    func infoFixturesCoverTheEdges() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/places/media/107/info", .json(try fixture("info-night.json")))
        h.transport.stub("GET", "/api/places/media/110/info", .json(try fixture("info-bare.json")))
        let api = LivePlacesAPI(client: h.api)
        let night = ExifInfo(wire: try await api.info(id: "107"))
        #expect(night.isLongExposure)
        #expect(PlacesFormat.parameters(night).last == ExposureParameter(text: "3.5 s", systemImage: "moon.fill"))
        let bare = ExifInfo(wire: try await api.info(id: "110"))
        #expect(bare.camera.isEmpty)
        #expect(PlacesFormat.parameters(bare).isEmpty)
        #expect(PlacesFormat.lensLine(bare) == nil)
        #expect(PlacesFormat.resolutionLine(bare) == "292 KB")
    }

    @Test("视频：GET /api/places/media/<编号>/file?v=<修订号>，整段下载，时限放宽到 300 秒")
    func videoDownload() async throws {
        let h = APIHarness()
        let bytes = Data([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70])
        h.transport.stub("GET", "/api/places/media/103/file", .bytes(bytes, contentType: "video/mp4"))
        let data = try await LivePlacesAPI(client: h.api).video(for: try video())
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/places/media/103/file")
        #expect(sent.query == "v=1")
        #expect(sent.urlRequest.timeoutInterval == 300)
        #expect(data == bytes)
    }
}
