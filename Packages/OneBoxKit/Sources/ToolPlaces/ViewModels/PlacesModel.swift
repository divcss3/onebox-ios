import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// PlaceGroup 是照片列表页要显示的东西：标题，加上条目从哪来；条目都是新的在前。
/// 它是导航路径上的值，所以只放可哈希的纯数据；条目本身到 `PlacesModel` 里按编号取。
struct PlaceGroup: Hashable, Identifiable, Sendable {
    /// Kind 说明条目是怎么来的，也就是进了列表之后它会不会变。
    enum Kind: Hashable, Sendable {
        /// bubble 是点开地图上的一个气泡：条目是点开那一刻气泡里的。
        case bubble
        /// searchResults 是搜索结果的「查看全部」：条目是点开那一刻命中的全部。
        case searchResults
        /// favorites 是右上角爱心打开的「我的收藏」：条目随爱心实时增减，`itemIDs` 不用。
        case favorites
    }

    let id: String
    let title: String
    let kind: Kind
    let itemIDs: [String]
}

/// PlacesRoute 是「地点」页在导航栈上推出来的页面。
enum PlacesRoute: Hashable {
    case group(PlaceGroup)
}

/// PlacesSearchPhase 是搜索词里「要问服务器」的那一部分走到了哪一步；只有带画面内容的词才会走到 running 与 failed。
enum PlacesSearchPhase: Equatable, Sendable {
    case idle
    /// running 是话还没问完：输入刚停（等一小会儿再问），或问了还没回来。结果先保持上一次的样子。
    case running
    /// failed 带着服务器的原话（模型没起来、库与模型对不上……）；地图上只剩手机上就能判断的筛选结果。
    case failed(String)
}

/// PlacesModel 是「地点」页的状态：读到的影像库、搜索词与结果、点过爱心的条目、定位、EXIF 与视频文件。
/// 影像库只读、在服务器上（`/api/places/*`，仅超管）；这里除了收藏（记在手机上）没有任何会改动数据的事。
@MainActor @Observable
final class PlacesModel {
    /// bubbleGap 是两个气泡中心至少要隔多少点，近于它就合并：比气泡的宽度（约 82 点）稍大一点，缩放时气泡不会叠在一起。
    nonisolated static let bubbleGap: Double = 88
    /// idleInterval 是没有地名要等时重读地点表的间隔：新照片同步到服务器之后，页面开着也会慢慢看到；回到前台时另外补读一次。
    nonisolated static let idleInterval: Duration = .seconds(600)
    /// namesInterval 是服务器还在起地名时重读的间隔：每次要下载整张地点表，所以不能太勤。
    nonisolated static let namesInterval: Duration = .seconds(20)
    /// maxNamePolls 是起地名最多连续等多少次（约十分钟）：服务器一直起不完（腾讯限额用尽之类）也不能无休止地读。
    nonisolated static let maxNamePolls = 30
    /// searchLimit 是一次语义搜索最多要回多少条（服务器的上限）。
    nonisolated static let searchLimit = 200

    let images: PlacesImages?
    /// autoplaysVideo 为假时播放器读到视频长度后停在起点等用户点播放（界面测试用）；为真时一读到就开始播。
    /// 放在模型里而不是环境值里：播放器所在的页面是推入的，根视图上设的环境值传不到它。
    let autoplaysVideo: Bool

    private let api: any PlacesAPI
    private let favoritesStore: any FavoritesStore
    private let owner: String
    private let clock: any Clock<Duration>
    private let nowProvider: @MainActor () -> Date
    private let toasts: ToastCenter?
    private let videoCache: PlacesVideoCache

    /// state 是影像库的读取状态；读到之后刷新失败不会换掉旧数据（过期的地图比一片空白有用）。
    private(set) var state: LoadState<PlacesLibrary> = .loading
    /// query 是搜索框里的字，每个字符的变化都会实时筛地图上的气泡。
    private(set) var query = ""
    private(set) var searchPhase: PlacesSearchPhase = .idle
    /// matchingItems 是当前搜索词命中的条目（新的在前）；没有搜索词就是全部。
    private(set) var matchingItems: [MediaItem] = []
    private(set) var matchingByPlace: [String: [MediaItem]] = [:]
    private(set) var favorites: Set<String>
    /// location 是点过「定位」之后的位置（系统给的 WGS-84），地图上显示蓝点；没定位过是 nil。
    private(set) var location: PlacesCoordinate?
    private(set) var isLocating = false

    /// Outcome 是搜索词落实之后的结果：手机上判断的那部分，加上服务器按语义命中的条目（没有要问服务器的词时是 nil）。
    private struct Outcome {
        let query: PlacesQuery
        let hits: [String: [MatchRange]]?
    }

    @ObservationIgnored private var outcome: Outcome?
    /// pendingQuery 是等着去问服务器的搜索词（`runSearch` 取它）。
    @ObservationIgnored private var pendingQuery: PlacesQuery?
    /// searchTicket 给每次发出的搜索编号：搜索词又变了、清空了，晚到的旧回答就作废。
    @ObservationIgnored private var searchTicket = 0
    @ObservationIgnored private var polling: PollingLoop?
    @ObservationIgnored private var namePolls = 0
    @ObservationIgnored private var infoCache: [String: ExifInfo] = [:]

    init(
        api: any PlacesAPI, images: PlacesImages? = nil, owner: String,
        favorites: any FavoritesStore = UserDefaultsFavoritesStore(), now: @escaping @MainActor () -> Date = { .now },
        clock: any Clock<Duration> = ContinuousClock(), toasts: ToastCenter? = nil,
        videoCache: PlacesVideoCache = PlacesVideoCache(), autoplaysVideo: Bool = true
    ) {
        self.api = api
        self.images = images
        self.autoplaysVideo = autoplaysVideo
        self.owner = owner
        favoritesStore = favorites
        nowProvider = now
        self.clock = clock
        self.toasts = toasts
        self.videoCache = videoCache
        self.favorites = favorites.read(owner: owner)
    }

    /// library 是此刻读到的影像库；还没读到时是一座空库。
    var library: PlacesLibrary { state.value ?? .empty }

    var calendar: Calendar { library.calendar }

    // MARK: 读取与轮询

    /// start 开始读取并轮询：立刻读一次，之后每隔一阵重读一次；有地名在排队时读得勤一些。只有第一次调用有效。
    func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.idleInterval, clock: clock) { [weak self] in
            await self?.reload()
        }
        polling = loop
        loop.start()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    func pause() { polling?.pause() }

    func resume() { polling?.resume() }

    /// retry 是「重试」：失败态回到加载中，立刻读一次并等它读完。
    func retry() async {
        if let polling {
            await polling.refresh()
        } else {
            await reload()
        }
    }

    /// reload 读一次地点表。已有数据时失败就留着旧的；解析与建索引放在主线程之外，上万个条目不卡界面。
    func reload() async {
        state.restart()
        do {
            let wire = try await api.points()
            let library = await Task.detached(priority: .userInitiated) { PlacesLibrary(wire: wire) }.value
            guard !Task.isCancelled else { return }
            state.finish(.success(library))
            applyMatching()
            adjustPolling(for: library)
        } catch {
            guard !Task.isCancelled else { return }
            state.finish(.failure(error))
        }
    }

    /// adjustPolling 按地名的进度换轮询间隔：还在排队就勤一点（有上限），起完了或起不了就回到慢的。
    private func adjustPolling(for library: PlacesLibrary) {
        if library.pending == 0 { namePolls = 0 }
        if library.pending > 0, library.namesError.isEmpty, namePolls < Self.maxNamePolls {
            namePolls += 1
            polling?.interval = Self.namesInterval
        } else {
            polling?.interval = Self.idleInterval
        }
    }

    // MARK: 搜索与聚合

    var isSearching: Bool { !PlacesQuery.terms(query).isEmpty }

    /// setQuery 是搜索框里的字变了。手机上就能判断的词（时间、类型、收藏、地点）立刻筛；
    /// 带画面内容的词先不动结果，等输入告一段落由页面调 `runSearch` 去问服务器。
    func setQuery(_ text: String) {
        guard text != query else { return }
        query = text
        // 搜索词一变，在途的旧回答就作废。
        searchTicket += 1
        let parsed = PlacesQuery.parse(text, places: library.places)
        pendingQuery = nil
        guard !parsed.isBlank else {
            outcome = nil
            searchPhase = .idle
            applyMatching()
            return
        }
        guard parsed.needsServer else {
            outcome = Outcome(query: parsed, hits: nil)
            searchPhase = .idle
            applyMatching()
            return
        }
        pendingQuery = parsed
        searchPhase = .running
    }

    /// runSearch 把要问服务器的那部分搜索词发出去，回来之后换上新的结果；输入又变了，页面会取消它。
    func runSearch() async {
        guard let parsed = pendingQuery, parsed.needsServer else { return }
        searchTicket += 1
        let ticket = searchTicket
        searchPhase = .running
        let request = PlacesSearchRequest(
            text: parsed.semanticText, year: parsed.year, month: parsed.month, kind: parsed.kind,
            limit: Self.searchLimit)
        let wire: SearchWire
        do {
            wire = try await api.search(request)
        } catch {
            guard !Task.isCancelled, ticket == searchTicket else { return }
            // 问不成时语义命中为空（不能假装搜到了），页面显示服务器的原话；搜索词留着，下次回到页面会再问一次。
            outcome = Outcome(query: parsed, hits: [:])
            searchPhase = .failed(describeError(error))
            applyMatching()
            return
        }
        guard !Task.isCancelled, ticket == searchTicket else { return }
        var hits: [String: [MatchRange]] = [:]
        for hit in wire.items {
            hits[String(hit.id)] = hit.ranges.map { MatchRange(start: $0.start, end: $0.end, score: $0.score) }
        }
        outcome = Outcome(query: parsed, hits: hits)
        // 问完了就不再等着问：从列表页回到地图时页面会再调一次 `runSearch`，不该为同一句话重复请求。
        pendingQuery = nil
        searchPhase = .idle
        applyMatching()
    }

    /// applyMatching 按搜索结果与收藏重新算出命中的条目，以及它们在各地点的分布。
    private func applyMatching() {
        let library = self.library
        guard let outcome else {
            matchingItems = library.items
            matchingByPlace = library.itemsByPlace
            return
        }
        let items = library.items.filter { item in
            guard outcome.query.accepts(item, place: library.place(id: item.placeID), favorites: favorites) else {
                return false
            }
            if let hits = outcome.hits { return hits[item.id] != nil }
            return true
        }
        matchingItems = items
        matchingByPlace = Dictionary(grouping: items, by: \.placeID)
    }

    /// ranges 是一段视频里与搜索词相配的时间段（秒）；不是搜索命中的、或照片，是空数组。
    func ranges(for item: MediaItem) -> [MatchRange] {
        outcome?.hits?[item.id] ?? []
    }

    /// clusters 按视野把命中的条目聚成气泡；气泡的位置是地图坐标（`Place.mapLatitude`）。
    func clusters(in viewport: MapViewport) -> [PlaceCluster] {
        let anchors = library.places.compactMap { place -> PlaceAnchor? in
            guard let items = matchingByPlace[place.id], !items.isEmpty else { return nil }
            let point = MapProjection.project(latitude: place.mapLatitude, longitude: place.mapLongitude)
            return PlaceAnchor(placeID: place.id, x: point.x, y: point.y, items: items)
        }
        return PlaceClustering.clusters(anchors: anchors, minimumGap: Self.bubbleGap / viewport.pointsPerUnit)
    }

    /// framing 是框住全部命中地点的镜头（地图坐标）；没有命中时是 nil。`visibleTop` 与 `visibleBottom` 见 `MapFraming.region`。
    func framing(visibleTop: Double = 0, visibleBottom: Double = 1) -> MapFraming.Region? {
        MapFraming.region(
            for: library.places.filter { !(matchingByPlace[$0.id]?.isEmpty ?? true) }.map {
                ($0.mapLatitude, $0.mapLongitude)
            },
            visibleTop: visibleTop, visibleBottom: visibleBottom)
    }

    // MARK: 气泡与列表

    func group(for cluster: PlaceCluster) -> PlaceGroup {
        PlaceGroup(
            id: cluster.id, title: PlaceTitle.title(for: cluster.placeIDs.compactMap { library.place(id: $0) }),
            kind: .bubble, itemIDs: cluster.itemIDs)
    }

    /// resultsGroup 是「查看全部」要打开的列表：当前搜索命中的全部条目，标题是搜索词。
    /// 没在搜索、或什么也没搜到时是 nil，右上角就没有「查看全部」。
    var resultsGroup: PlaceGroup? {
        guard isSearching else { return nil }
        let ids = matchingItems.map(\.id)
        guard !ids.isEmpty else { return nil }
        return PlaceGroup(
            id: "search:\(PlacesQuery.terms(query).joined(separator: " "))",
            title: query.trimmingCharacters(in: .whitespacesAndNewlines), kind: .searchResults, itemIDs: ids)
    }

    /// favoritesGroup 是右上角爱心打开的「我的收藏」。
    let favoritesGroup = PlaceGroup(id: "favorites", title: PlacesCopy.favorites, kind: .favorites, itemIDs: [])

    /// items 取一个分组里的条目（新的在前）：「我的收藏」读此刻点过爱心的，别的读分组里记着的那些。
    func items(in group: PlaceGroup) -> [MediaItem] {
        switch group.kind {
        case .favorites: library.items.filter { favorites.contains($0.id) }
        case .bubble, .searchResults: group.itemIDs.compactMap { library.item(id: $0) }
        }
    }

    func item(id: String) -> MediaItem? { library.item(id: id) }

    func place(of item: MediaItem) -> Place? { library.place(id: item.placeID) }

    func coverItem(of cluster: PlaceCluster) -> MediaItem? { library.item(id: cluster.coverItemID) }

    // MARK: 收藏

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
        favoritesStore.write(favorites, owner: owner)
        // 搜索词里带「收藏」时，结果随爱心实时增减。
        if outcome?.query.wantsFavorites == true { applyMatching() }
    }

    // MARK: 定位

    /// mapLocation 是蓝点在 Apple 地图上该摆的位置：定位给的是 WGS-84，要像照片的坐标一样先换成地图坐标（`MapDatum`）。
    var mapLocation: PlacesCoordinate? { location.map { MapDatum.mapCoordinate(of: $0) } }

    /// locate 取一次位置，成功后地图上亮起蓝点并返回位置；失败弹一条提示并返回 nil。点得快时后面的点击不理。
    func locate(with locator: PlacesLocator) async -> PlacesCoordinate? {
        guard !isLocating else { return nil }
        isLocating = true
        defer { isLocating = false }
        do {
            let coordinate = try await locator.locate()
            location = coordinate
            return coordinate
        } catch is CancellationError {
            return nil
        } catch let error as PlacesLocationError {
            toasts?.error(error == .denied ? PlacesCopy.locationDenied : PlacesCopy.locationUnavailable)
            return nil
        } catch {
            toasts?.error(PlacesCopy.locationUnavailable)
            return nil
        }
    }

    // MARK: 详情

    /// info 取一个条目的 EXIF；取到的记在内存里，同一个条目再打开信息卡片不用再等。
    func info(for item: MediaItem) async throws -> ExifInfo {
        if let known = infoCache[item.id] { return known }
        let info = ExifInfo(wire: try await api.info(id: item.id))
        infoCache[item.id] = info
        return info
    }

    /// videoFile 把一段视频下载到本机临时目录并返回文件地址，播放器从本地文件放；下载过的直接用。
    func videoFile(for item: MediaItem) async throws -> URL {
        if let existing = videoCache.existing(for: item) { return existing }
        let data = try await api.video(for: item)
        let cache = videoCache
        return try await Task.detached(priority: .userInitiated) { try cache.store(data, for: item) }.value
    }

    // MARK: 文字

    func timeLabel(of item: MediaItem) -> String {
        PlacesFormat.timeLabel(item.takenAt, now: nowProvider(), calendar: library.calendar)
    }
}
