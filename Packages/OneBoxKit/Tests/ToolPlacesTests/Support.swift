import Foundation
import OneBoxDesign
import OneBoxTestSupport
import Synchronization

@testable import ToolPlaces

/// Fixed 是测试里用的固定日历、「现在」与一座小库：北京时间 2026-12-17 20:00，与界面测试的夹具（`FixturePlaces.now`）同一时刻。
/// 小库有 3 个地点、13 个条目（3 段视频），与 `Fixtures/places/points.json` 是同一份数据：那份是接口的样子，这里直接构造。
enum Fixed {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt
        return calendar
    }()

    static let now: Date = date(2026, 12, 17, 20, 0)
    /// tzOffset 是东八区的秒数，库里年、月所用的时区。
    static let tzOffset = 28800
    /// videoSeconds 是三段视频的时长。
    static let videoSeconds = 12

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
            ?? .distantPast
    }

    static let spots: [SpotWire] = [
        SpotWire(id: "spot-park", name: "示例公园", district: "南山区", city: "深圳市", lat: 22.54, lng: 113.93, count: 5),
        SpotWire(id: "spot-pier", name: "示例码头", district: "滨海区", city: "深圳市", lat: 22.48, lng: 114.32, count: 4),
        SpotWire(id: "spot-peak", name: "示例山顶", district: "龙岗区", city: "深圳市", lat: 22.76, lng: 114.18, count: 4),
    ]

    private struct Entry {
        let id: Int
        let spot: Int
        let takenAt: Date
        var video = false
        var width = 4032.0
        var height = 3024.0
    }

    private static func entries() -> [Entry] {
        [
            Entry(id: 101, spot: 0, takenAt: date(2026, 12, 17, 15, 58)),
            Entry(id: 102, spot: 0, takenAt: date(2026, 12, 16, 9, 20), width: 3024, height: 4032),
            Entry(id: 103, spot: 0, takenAt: date(2026, 11, 2, 18, 30), video: true, width: 1920, height: 1080),
            Entry(id: 104, spot: 1, takenAt: date(2026, 12, 10, 7, 45)),
            Entry(id: 105, spot: 1, takenAt: date(2026, 11, 20, 17, 5), width: 6000, height: 4000),
            Entry(id: 106, spot: 1, takenAt: date(2026, 8, 15, 12, 0), video: true, width: 1920, height: 1080),
            Entry(id: 107, spot: 2, takenAt: date(2026, 12, 1, 22, 10)),
            Entry(id: 108, spot: 2, takenAt: date(2026, 8, 3, 16, 40), width: 3024, height: 4032),
            Entry(id: 109, spot: 2, takenAt: date(2025, 12, 24, 20, 15)),
            Entry(id: 110, spot: 0, takenAt: date(2025, 6, 18, 11, 30)),
            Entry(id: 111, spot: 0, takenAt: date(2025, 6, 18, 11, 45)),
            Entry(id: 112, spot: 2, takenAt: date(2025, 12, 25, 9, 0), video: true, width: 1920, height: 1080),
            Entry(id: 113, spot: 1, takenAt: date(2025, 6, 30, 19, 10)),
        ]
    }

    /// row 造 `points` 里的一行：`[编号, 纬度, 经度, 拍摄时间, 是否视频, 宽, 高, 时长, 修订号, 地点下标]`。
    static func row(
        id: Int, spot: Int = 0, takenAt: Date, video: Bool = false, width: Double = 4032, height: Double = 3024,
        duration: Double = 0, revision: Double = 1
    ) -> [Double] {
        let place = spots[spot]
        return [
            Double(id), place.lat, place.lng, takenAt.timeIntervalSince1970, video ? 1 : 0, width, height, duration,
            revision, Double(spot),
        ]
    }

    static func wire(pending: Int = 0, namesError: String = "") -> PointsWire {
        let rows = entries().map {
            row(
                id: $0.id, spot: $0.spot, takenAt: $0.takenAt, video: $0.video, width: $0.width, height: $0.height,
                duration: $0.video ? Double(videoSeconds) : 0)
        }
        return PointsWire(
            snapshot: 7, tzOffset: tzOffset, namesRev: 3, pending: pending, namesError: namesError, spots: spots,
            points: rows)
    }

    static func library() -> PlacesLibrary { PlacesLibrary(wire: wire()) }
}

/// StubPlacesAPI 是 `PlacesAPI` 的替身：每个接口回什么由测试给的闭包决定（默认回小库与几句现成的回答），并记下被问了几次、问了什么。
final class StubPlacesAPI: PlacesAPI, Sendable {
    struct Log: Sendable {
        var points = 0
        var searches: [PlacesSearchRequest] = []
        var infos: [String] = []
        var videos: [String] = []
    }

    private let pointsHandler: @Sendable () async throws -> PointsWire
    private let searchHandler: @Sendable (PlacesSearchRequest) async throws -> SearchWire
    private let infoHandler: @Sendable (String) async throws -> InfoWire
    private let videoHandler: @Sendable (MediaItem) async throws -> Data
    private let state = Mutex(Log())

    init(
        points: @escaping @Sendable () async throws -> PointsWire = { Fixed.wire() },
        search: @escaping @Sendable (PlacesSearchRequest) async throws -> SearchWire = { _ in
            SearchWire(total: 0, items: [])
        },
        info: @escaping @Sendable (String) async throws -> InfoWire = { _ in
            InfoWire(
                sourceExt: "heic", sourceSize: 2_000_000,
                exif: ExifWire(make: "Apple", model: "iPhone 16", width: 4032, height: 3024))
        },
        video: @escaping @Sendable (MediaItem) async throws -> Data = { _ in Data([1, 2, 3, 4]) }
    ) {
        pointsHandler = points
        searchHandler = search
        infoHandler = info
        videoHandler = video
    }

    var log: Log { state.withLock { $0 } }

    func points() async throws -> PointsWire {
        state.withLock { $0.points += 1 }
        return try await pointsHandler()
    }

    func search(_ request: PlacesSearchRequest) async throws -> SearchWire {
        state.withLock { $0.searches.append(request) }
        return try await searchHandler(request)
    }

    func info(id: String) async throws -> InfoWire {
        state.withLock { $0.infos.append(id) }
        return try await infoHandler(id)
    }

    func video(for item: MediaItem) async throws -> Data {
        state.withLock { $0.videos.append(item.id) }
        return try await videoHandler(item)
    }
}

/// Rig 把一个 `PlacesModel` 与它的替身装在一起；收藏放内存、视频缓存放独一无二的临时目录，测试之间互不影响。
@MainActor
enum Rig {
    static let owner = "boss@example.test"

    static func tempVideoCache() -> PlacesVideoCache {
        PlacesVideoCache(
            directory: FileManager.default.temporaryDirectory
                .appendingPathComponent("places-test-\(UUID().uuidString)", isDirectory: true))
    }

    static func model(
        api: StubPlacesAPI = StubPlacesAPI(), favorites: any FavoritesStore = MemoryFavoritesStore(),
        clock: ManualClock = ManualClock(), toasts: ToastCenter? = nil, videoCache: PlacesVideoCache = tempVideoCache()
    ) -> PlacesModel {
        PlacesModel(
            api: api, images: nil, owner: owner, favorites: favorites, now: { Fixed.now }, clock: clock,
            toasts: toasts, videoCache: videoCache)
    }

    /// loaded 造一个模型并读好地点表。
    static func loaded(
        api: StubPlacesAPI = StubPlacesAPI(), favorites: any FavoritesStore = MemoryFavoritesStore(),
        clock: ManualClock = ManualClock(), toasts: ToastCenter? = nil, videoCache: PlacesVideoCache = tempVideoCache()
    ) async -> PlacesModel {
        let instance = model(api: api, favorites: favorites, clock: clock, toasts: toasts, videoCache: videoCache)
        await instance.reload()
        return instance
    }
}
