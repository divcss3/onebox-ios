import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolPlaces

@MainActor
struct PlacesModelTests {
    // MARK: 读取与轮询

    @Test("读到影像库：条目与地点都在，没有搜索词时命中的就是全部")
    func loadsTheLibrary() async {
        let api = StubPlacesAPI()
        let model = Rig.model(api: api)
        #expect(model.state.value == nil)
        await model.reload()
        #expect(model.library.items.count == 13)
        #expect(model.matchingItems.count == 13)
        #expect(model.matchingByPlace.count == 3)
        #expect(api.log.points == 1)
    }

    @Test("第一次读失败：进入失败态并带着服务器的话；重试读到了就换成数据")
    func failureThenRetry() async {
        let calls = CallCounter()
        let api = StubPlacesAPI(points: {
            calls.increment()
            if calls.count == 1 { throw ApiError(status: 502, message: "影像库暂时读不到") }
            return Fixed.wire()
        })
        let model = Rig.model(api: api)
        await model.reload()
        #expect(model.state.failureMessage == "影像库暂时读不到")
        #expect(model.library.items.isEmpty)
        await model.retry()
        #expect(model.state.value != nil)
        #expect(model.library.items.count == 13)
    }

    @Test("读到之后刷新失败：留着旧数据，不换成失败页")
    func keepsTheOldDataWhenARefreshFails() async {
        let calls = CallCounter()
        let api = StubPlacesAPI(points: {
            calls.increment()
            if calls.count > 1 { throw ApiError(status: 502, message: "暂时读不到") }
            return Fixed.wire()
        })
        let model = await Rig.loaded(api: api)
        await model.reload()
        #expect(model.state.value != nil)
        #expect(model.state.failureMessage == nil)
        #expect(model.library.items.count == 13)
    }

    @Test("开始时读一次；没有地名在排队就隔很久才重读，后台不读，回到前台补读一次")
    func pollsSlowlyWhenNothingIsPending() async {
        let api = StubPlacesAPI()
        let clock = ManualClock()
        let model = Rig.model(api: api, clock: clock)
        model.start()
        model.start()
        #expect(await eventually { model.state.value != nil })
        #expect(api.log.points == 1)

        #expect(await clock.waitForSleepers())
        await clock.advance(by: PlacesModel.idleInterval - .seconds(1))
        #expect(api.log.points == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.log.points == 2 })

        model.pause()
        await clock.advance(by: PlacesModel.idleInterval)
        #expect(api.log.points == 2)
        model.resume()
        #expect(await eventually { api.log.points == 3 })
    }

    @Test("服务器还在起地名：每 20 秒读一次，最多连着读 30 次，之后回到慢的间隔")
    func pollsFasterWhileNamesArePending() async {
        let api = StubPlacesAPI(points: { Fixed.wire(pending: 2) })
        let clock = ManualClock()
        let model = Rig.model(api: api, clock: clock)
        model.start()
        #expect(await eventually { api.log.points == 1 })
        for expected in 2...(PlacesModel.maxNamePolls + 1) {
            #expect(await clock.waitForSleepers())
            await clock.advance(by: PlacesModel.namesInterval)
            #expect(await eventually { api.log.points == expected })
        }
        #expect(await clock.waitForSleepers())
        await clock.advance(by: PlacesModel.namesInterval)
        #expect(api.log.points == PlacesModel.maxNamePolls + 1)
        await clock.advance(by: PlacesModel.idleInterval)
        #expect(await eventually { api.log.points == PlacesModel.maxNamePolls + 2 })
    }

    @Test("地名起不下去（比如没配地图 Key）：不加快重读")
    func doesNotSpeedUpWhenNamingFailed() async {
        let api = StubPlacesAPI(points: { Fixed.wire(pending: 3, namesError: "没配腾讯地图的 Key") })
        let clock = ManualClock()
        let model = Rig.model(api: api, clock: clock)
        model.start()
        #expect(await eventually { api.log.points == 1 })
        #expect(model.library.namesError == "没配腾讯地图的 Key")
        #expect(await clock.waitForSleepers())
        await clock.advance(by: PlacesModel.namesInterval)
        #expect(api.log.points == 1)
        await clock.advance(by: PlacesModel.idleInterval)
        #expect(await eventually { api.log.points == 2 })
    }

    @Test("地名到了之后重读：搜索词里的地点词按新名字重新判断，不会指向别的地点")
    func placeTermsFollowRenaming() async {
        let calls = CallCounter()
        let api = StubPlacesAPI(points: {
            calls.increment()
            guard calls.count > 1 else { return Fixed.wire() }
            var spots = Fixed.spots
            spots[1] = SpotWire(
                id: "spot-pier", name: "新名字", district: "", city: "深圳市", lat: spots[1].lat, lng: spots[1].lng,
                count: 4)
            return PointsWire(
                snapshot: 8, tzOffset: Fixed.tzOffset, namesRev: 4, pending: 0, namesError: "", spots: spots,
                points: Fixed.wire().points)
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("示例码头")
        #expect(model.matchingItems.count == 4)
        await model.reload()
        #expect(model.matchingItems.isEmpty)
    }

    // MARK: 手机上就能判断的搜索

    @Test("年份、月份、类型与地点的词立刻筛，几个词一起要都满足，不去问服务器")
    func localTermsFilterImmediately() async {
        let api = StubPlacesAPI()
        let model = await Rig.loaded(api: api)

        model.setQuery("2025")
        #expect(model.matchingItems.map(\.id) == ["112", "109", "113", "111", "110"])
        model.setQuery("视频")
        #expect(model.matchingItems.map(\.id) == ["103", "106", "112"])
        model.setQuery("2026 视频")
        #expect(model.matchingItems.map(\.id) == ["103", "106"])
        model.setQuery("示例码头")
        #expect(model.matchingItems.map(\.id) == ["104", "105", "106", "113"])
        model.setQuery("示例码头 视频")
        #expect(model.matchingItems.map(\.id) == ["106"])
        model.setQuery("8月")
        #expect(model.matchingItems.map(\.id) == ["106", "108"])
        #expect(model.searchPhase == .idle)
        #expect(api.log.searches.isEmpty)

        model.setQuery("")
        #expect(model.matchingItems.count == 13)
        #expect(!model.isSearching)
    }

    @Test("搜到东西时，「查看全部」是命中的全部条目，标题就是搜索词；没搜到或没在搜就没有")
    func resultsGroup() async throws {
        let model = await Rig.loaded()
        #expect(model.resultsGroup == nil)
        model.setQuery(" 2025 ")
        let group = try #require(model.resultsGroup)
        #expect(group.kind == .searchResults)
        #expect(group.title == "2025")
        #expect(group.id == "search:2025")
        #expect(group.itemIDs == model.matchingItems.map(\.id))
        #expect(model.items(in: group).map(\.id) == group.itemIDs)
        model.setQuery("2030")
        #expect(model.resultsGroup == nil)
        model.setQuery("  \u{3000} ")
        #expect(model.resultsGroup == nil)
        #expect(!model.isSearching)
    }

    @Test("搜索词没变就不重算")
    func sameQueryIsIgnored() async {
        let api = StubPlacesAPI()
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        model.setQuery("dock")
        #expect(model.searchPhase == .running)
        await model.runSearch()
        model.setQuery("dock")
        #expect(model.searchPhase == .idle)
        #expect(api.log.searches.count == 1)
    }

    // MARK: 问服务器的搜索

    @Test("画面内容的词交给服务器：先不动结果，问完换成命中的条目，视频带着命中的时间段")
    func semanticSearchAsksTheServer() async throws {
        let ranges = [RangeWire(start: 2, end: 5, score: 0.38)]
        let api = StubPlacesAPI(search: { _ in
            SearchWire(
                total: 2,
                items: [
                    SearchHitWire(id: 104, score: 0.41, ranges: []),
                    SearchHitWire(id: 106, score: 0.38, ranges: ranges),
                ])
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        #expect(model.searchPhase == .running)
        #expect(model.matchingItems.count == 13, "问完之前保持上一次的样子")

        await model.runSearch()
        #expect(model.searchPhase == .idle)
        #expect(model.matchingItems.map(\.id) == ["104", "106"])
        let video = try #require(model.item(id: "106"))
        let photo = try #require(model.item(id: "104"))
        #expect(model.ranges(for: video) == [MatchRange(start: 2, end: 5, score: 0.38)])
        #expect(model.ranges(for: photo).isEmpty)
        let sent = try #require(api.log.searches.first)
        #expect(sent.text == "dock")
        #expect(sent.limit == PlacesModel.searchLimit)
        #expect(sent.year == nil && sent.month == nil && sent.kind == nil)
    }

    @Test("时间与类型的词跟着问题一起发给服务器；服务器给的条目还要过手机上的筛选")
    func hitsStillFollowTheLocalFilters() async throws {
        let api = StubPlacesAPI(search: { _ in
            SearchWire(
                total: 2,
                items: [SearchHitWire(id: 104, score: 0.4, ranges: []), SearchHitWire(id: 109, score: 0.3, ranges: [])])
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("2026年12月 照片 dock")
        await model.runSearch()
        let sent = try #require(api.log.searches.first)
        #expect(sent.text == "dock")
        #expect(sent.year == 2026)
        #expect(sent.month == 12)
        #expect(sent.kind == .photo)
        #expect(model.matchingItems.map(\.id) == ["104"], "109 是 2025 年的，服务器多给了也不显示")
    }

    @Test("搜索失败：结果为空、页面显示服务器的原话；清掉搜索词就回到全部")
    func searchFailure() async {
        let api = StubPlacesAPI(search: { _ in throw ApiError(status: 503, message: "连不上 llama-server：模型还没有启动") })
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        await model.runSearch()
        #expect(model.searchPhase == .failed("连不上 llama-server：模型还没有启动"))
        #expect(model.matchingItems.isEmpty)
        model.setQuery("")
        #expect(model.searchPhase == .idle)
        #expect(model.matchingItems.count == 13)
    }

    @Test("问完的搜索不会再问：回到页面时再调一次也不重复请求；失败的会再问")
    func answeredSearchIsNotRepeated() async {
        let calls = CallCounter()
        let api = StubPlacesAPI(search: { _ in
            calls.increment()
            if calls.count == 1 { throw ApiError(status: 503, message: "模型还没有启动") }
            return SearchWire(total: 1, items: [SearchHitWire(id: 104, score: 0.4, ranges: [])])
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        await model.runSearch()
        #expect(model.searchPhase == .failed("模型还没有启动"))
        await model.runSearch()
        #expect(model.searchPhase == .idle)
        #expect(model.matchingItems.map(\.id) == ["104"])
        await model.runSearch()
        #expect(api.log.searches.count == 2)
    }

    @Test("晚到的旧回答作废：搜索词又变了，先发出去的那次回来也不换结果")
    func staleAnswerIsIgnored() async {
        let hold = Hold()
        hold.isOn = true
        let api = StubPlacesAPI(search: { request in
            await hold.wait()
            let id = request.text == "dock" ? 104 : 105
            return SearchWire(total: 1, items: [SearchHitWire(id: id, score: 0.4, ranges: [])])
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        let first = Task { await model.runSearch() }
        #expect(await eventually { hold.count == 1 })

        hold.isOn = false
        model.setQuery("sunset")
        await model.runSearch()
        #expect(model.matchingItems.map(\.id) == ["105"])

        hold.release()
        await first.value
        #expect(model.matchingItems.map(\.id) == ["105"])
        #expect(model.searchPhase == .idle)
        #expect(model.query == "sunset")
    }

    @Test("问的途中把搜索词清空：晚到的回答也不会把结果换回去")
    func clearingTheQueryCancelsTheAnswer() async {
        let hold = Hold()
        hold.isOn = true
        let api = StubPlacesAPI(search: { _ in
            await hold.wait()
            return SearchWire(total: 1, items: [SearchHitWire(id: 104, score: 0.4, ranges: [])])
        })
        let model = await Rig.loaded(api: api)
        model.setQuery("dock")
        let task = Task { await model.runSearch() }
        #expect(await eventually { hold.count == 1 })

        model.setQuery("")
        hold.release()
        await task.value
        #expect(model.matchingItems.count == 13)
        #expect(model.searchPhase == .idle)
    }

    @Test("没有要问服务器的词时，runSearch 什么也不做")
    func runSearchWithoutAPendingQuery() async {
        let api = StubPlacesAPI()
        let model = await Rig.loaded(api: api)
        await model.runSearch()
        model.setQuery("2025")
        await model.runSearch()
        #expect(api.log.searches.isEmpty)
    }

    // MARK: 气泡、列表与镜头

    @Test("缩放地图：靠近时每个地点一个气泡，拉远了合成一个；点开得到的分组就是那一刻气泡里的条目")
    func clustersFollowTheViewport() async throws {
        let model = await Rig.loaded()
        let near = model.clusters(
            in: MapViewport.region(
                latitude: 22.6, longitude: 114.1, latitudeSpan: 0.6, longitudeSpan: 0.6, viewWidth: 400))
        #expect(near.count == 3)

        let far = model.clusters(
            in: MapViewport.region(
                latitude: 22.6, longitude: 114.1, latitudeSpan: 20, longitudeSpan: 20, viewWidth: 400))
        let merged = try #require(far.first)
        #expect(far.count == 1)
        #expect(merged.count == 13)
        let group = model.group(for: merged)
        #expect(group.kind == .bubble)
        #expect(group.title == "深圳市")
        #expect(group.itemIDs == merged.itemIDs)
        #expect(model.items(in: group).map(\.id) == merged.itemIDs)
        #expect(model.coverItem(of: merged)?.id == "101")

        let single = try #require(near.first { $0.placeIDs == ["spot-pier"] })
        #expect(model.group(for: single).title == "示例码头 (滨海区)")
    }

    @Test("搜索之后气泡只剩命中的地点")
    func clustersShowOnlyMatches() async {
        let model = await Rig.loaded()
        model.setQuery("示例码头")
        let clusters = model.clusters(
            in: MapViewport.region(
                latitude: 22.6, longitude: 114.1, latitudeSpan: 0.6, longitudeSpan: 0.6, viewWidth: 400))
        #expect(clusters.map(\.placeIDs) == [["spot-pier"]])
        #expect(clusters.first?.count == 4)
    }

    @Test("镜头框住命中的地点（地图坐标）；一个地点用最小跨度，没有命中时没有镜头")
    func framingFollowsTheQuery() async throws {
        let model = await Rig.loaded()
        let all = try #require(model.framing())
        #expect(all.latitudeSpan > 0.2)

        model.setQuery("示例山顶")
        let region = try #require(model.framing())
        // 示例山顶在深圳（22.76, 114.18），地图上用的火星坐标；数值来自后端 `places/gcj.go` 同一个算法。
        #expect(abs(region.latitude - 22.757256482) < 1e-8)
        #expect(abs(region.longitude - 114.184966601) < 1e-8)
        #expect(region.latitudeSpan == 0.02)

        model.setQuery("2030")
        #expect(model.framing() == nil)
    }

    @Test("气泡摆在地图坐标上（大陆的是火星坐标），不是服务器给的 WGS-84")
    func bubblesSitOnMapCoordinates() async throws {
        let model = await Rig.loaded()
        model.setQuery("示例山顶")
        let viewport = MapViewport.region(
            latitude: 22.6, longitude: 114.1, latitudeSpan: 0.6, longitudeSpan: 0.6, viewWidth: 400)
        let peak = try #require(model.clusters(in: viewport).first)
        // 数值来自后端 `places/gcj.go` 的同一个算法：深圳这一带偏出 0.003 度纬度、0.005 度经度。
        #expect(abs(peak.latitude - 22.757256482) < 1e-8)
        #expect(abs(peak.longitude - 114.184966601) < 1e-8)
        #expect(abs(peak.latitude - 22.76) > 0.002)
    }

    @Test("条目的时间标签按库的时区与「现在」写：今天、昨天、本年的日期、往年的日期")
    func timeLabels() async throws {
        let model = await Rig.loaded()
        let today = try #require(model.item(id: "101"))
        let yesterday = try #require(model.item(id: "102"))
        let thisYear = try #require(model.item(id: "104"))
        let lastYear = try #require(model.item(id: "109"))
        #expect(model.timeLabel(of: today) == "今天 15:58")
        #expect(model.timeLabel(of: yesterday) == "昨天 09:20")
        #expect(model.timeLabel(of: thisYear) == "12月10日 07:45")
        #expect(model.timeLabel(of: lastYear) == "2025年12月24日 20:15")
    }

    // MARK: 收藏

    @Test("收藏记在手机上，按登录的邮箱分开；换一个模型（比如重新打开页面）还在")
    func favoritesPersist() async {
        let store = MemoryFavoritesStore()
        let model = await Rig.loaded(favorites: store)
        #expect(model.favorites.isEmpty)
        model.toggleFavorite("101")
        model.toggleFavorite("103")
        #expect(model.isFavorite("101"))
        #expect(store.read(owner: Rig.owner) == ["101", "103"])
        model.toggleFavorite("101")
        #expect(!model.isFavorite("101"))

        let again = await Rig.loaded(favorites: store)
        #expect(again.favorites == ["103"])
        let someoneElse = PlacesModel(api: StubPlacesAPI(), owner: "other@example.test", favorites: store)
        #expect(someoneElse.favorites.isEmpty)
    }

    @Test("「我的收藏」随爱心实时增减，新的在前；搜索词里的「收藏」也跟着变")
    func favoritesGroupIsLive() async {
        let model = await Rig.loaded()
        let group = model.favoritesGroup
        #expect(group.kind == .favorites)
        #expect(group.title == "我的收藏")
        #expect(model.items(in: group).isEmpty)

        model.toggleFavorite("104")
        model.toggleFavorite("101")
        model.toggleFavorite("112")
        #expect(model.items(in: group).map(\.id) == ["101", "104", "112"])

        model.setQuery("收藏")
        #expect(model.matchingItems.map(\.id) == ["101", "104", "112"])
        model.toggleFavorite("104")
        #expect(model.matchingItems.map(\.id) == ["101", "112"])
        #expect(model.items(in: group).map(\.id) == ["101", "112"])
    }

    // MARK: 定位

    @Test("定位成功：记下位置并返回；失败弹一条提示，被拒绝与定不出来是两句话，失败不清掉上一次的位置")
    func locate() async {
        let toasts = ToastCenter(clock: ManualClock())
        let model = Rig.model(toasts: toasts)
        let here = PlacesCoordinate(latitude: 22.6, longitude: 114.1)

        let found = await model.locate(with: .fixed(here))
        #expect(found == here)
        #expect(model.location == here)
        #expect(!model.isLocating)
        #expect(toasts.toasts.isEmpty)

        let denied = await model.locate(with: .failing(.denied))
        #expect(denied == nil)
        #expect(toasts.toasts.map(\.message) == [PlacesCopy.locationDenied])
        let unavailable = await model.locate(with: .failing(.unavailable))
        #expect(unavailable == nil)
        #expect(toasts.toasts.map(\.message) == [PlacesCopy.locationDenied, PlacesCopy.locationUnavailable])
        #expect(model.location == here)
    }

    @Test("蓝点摆在地图坐标上：定位给的是 WGS-84，要换成火星坐标；没定位过就没有蓝点")
    func locationOnTheMap() async throws {
        let model = Rig.model()
        #expect(model.mapLocation == nil)

        _ = await model.locate(with: .fixed(PlacesCoordinate(latitude: 22.62, longitude: 114.1)))
        #expect(model.location == PlacesCoordinate(latitude: 22.62, longitude: 114.1))
        let onMap = try #require(model.mapLocation)
        // 数值来自后端 `places/gcj.go` 的同一个算法。
        #expect(abs(onMap.latitude - 22.617327789) < 1e-8)
        #expect(abs(onMap.longitude - 114.105127256) < 1e-8)
    }

    @Test("正在定位时再点不理：只定一次位")
    func locateIgnoresTapsWhileLocating() async {
        let hold = Hold()
        hold.isOn = true
        let calls = CallCounter()
        let spot = PlacesCoordinate(latitude: 1, longitude: 2)
        let locator = PlacesLocator {
            calls.increment()
            await hold.wait()
            return spot
        }
        let model = Rig.model()
        let first = Task { await model.locate(with: locator) }
        #expect(await eventually { model.isLocating })

        let second = await model.locate(with: locator)
        #expect(second == nil)
        hold.release()
        let result = await first.value
        #expect(result == spot)
        #expect(calls.count == 1)
    }

    // MARK: 详情

    @Test("EXIF 取到的记在内存里，同一张再打开信息卡片不再请求；失败不记")
    func infoIsCached() async throws {
        let calls = CallCounter()
        let api = StubPlacesAPI(info: { _ in
            calls.increment()
            if calls.count == 1 { throw ApiError(status: 502, message: "读不出来") }
            return InfoWire(sourceExt: "jpg", sourceSize: 1, exif: ExifWire(make: "Apple", model: "iPhone", iso: 100))
        })
        let model = await Rig.loaded(api: api)
        let item = try #require(model.item(id: "101"))
        do {
            _ = try await model.info(for: item)
            Issue.record("本该抛出服务器的错误")
        } catch {
            #expect(describeError(error) == "读不出来")
        }
        let info = try await model.info(for: item)
        #expect(info.camera == "Apple iPhone")
        #expect(info.iso == 100)
        _ = try await model.info(for: item)
        #expect(api.log.infos == ["101", "101"])
    }

    @Test("视频下载一次落成本机文件；再取同一段直接用，不再下载")
    func videoFileIsReused() async throws {
        let cache = Rig.tempVideoCache()
        defer { try? FileManager.default.removeItem(at: cache.directory) }
        let api = StubPlacesAPI(video: { _ in Data("fake-mp4".utf8) })
        let model = await Rig.loaded(api: api, videoCache: cache)
        let item = try #require(model.item(id: "103"))

        let url = try await model.videoFile(for: item)
        let bytes = try Data(contentsOf: url)
        #expect(bytes == Data("fake-mp4".utf8))
        let again = try await model.videoFile(for: item)
        #expect(again == url)
        #expect(api.log.videos == ["103"])
    }

    @Test("视频读到长度就开播与否由模型带着：默认要，界面测试里关掉")
    func autoplayFlagTravelsWithTheModel() {
        #expect(Rig.model().autoplaysVideo)
        #expect(!PlacesModel(api: StubPlacesAPI(), owner: Rig.owner, autoplaysVideo: false).autoplaysVideo)
    }
}
