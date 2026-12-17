import Foundation
import Testing

@testable import ToolPlaces

@MainActor
struct PlacesModelTests {
    private func makeModel() -> PlacesModel {
        PlacesModel(library: Fixed.library(), now: Fixed.now, calendar: Fixed.calendar)
    }

    @Test("没在搜索、全是空白、或什么也没搜到，都没有「查看全部」")
    func noResultsGroupWithoutMatches() {
        let model = makeModel()
        #expect(model.resultsGroup == nil)
        model.query = "  \u{3000} "
        #expect(model.resultsGroup == nil)
        model.query = "不存在的地方"
        #expect(model.resultsGroup == nil)
    }

    @Test("搜到东西时，「查看全部」打开的是命中的全部条目（新的在前），标题就是搜索词")
    func resultsGroupHoldsEveryMatch() throws {
        let model = makeModel()
        model.query = " 东京 "
        let group = try #require(model.resultsGroup)
        #expect(group.kind == .searchResults)
        #expect(group.title == "东京")
        #expect(group.itemIDs == model.matchingItems.map(\.id))
        let tokyo = model.library.items.filter { ["senso-ji", "shibuya"].contains($0.placeID) }
        #expect(Set(group.itemIDs) == Set(tokyo.map(\.id)), "东京只有浅草寺与涩谷十字路口两处")
        #expect(model.items(in: group).map(\.id) == group.itemIDs)
        #expect(zip(model.items(in: group), model.items(in: group).dropFirst()).allSatisfy { $0.takenAt >= $1.takenAt })
    }

    @Test("搜索词一变，「查看全部」的内容跟着变；两次不同的搜索不是同一个分组")
    func resultsGroupFollowsTheQuery() throws {
        let model = makeModel()
        model.query = "东京"
        let tokyo = try #require(model.resultsGroup)
        model.query = "香港"
        let hongKong = try #require(model.resultsGroup)
        #expect(tokyo != hongKong)
        #expect(tokyo.id != hongKong.id)
        #expect(Set(tokyo.itemIDs).isDisjoint(with: hongKong.itemIDs))
    }

    @Test("点开气泡得到的分组是点开那一刻气泡里的条目")
    func bubbleGroupHoldsTheClusterItems() throws {
        let model = makeModel()
        let clusters = model.clusters(in: PlacesMapDefaults.initialViewport)
        let cluster = try #require(clusters.first { $0.placeIDs.contains("fenghuang-yinghui") })
        let group = model.group(for: cluster)
        #expect(group.kind == .bubble)
        #expect(group.title == "光明区")
        #expect(group.itemIDs == cluster.itemIDs)
        #expect(model.items(in: group).map(\.id) == cluster.itemIDs)
    }

    @Test("「我的收藏」随爱心实时增减：取消一张它就少一张，新点的一张按拍摄时间排进去")
    func favoritesGroupIsLive() throws {
        let model = makeModel()
        let group = model.favoritesGroup
        #expect(group.kind == .favorites)
        #expect(group.title == "我的收藏")

        let before = model.items(in: group)
        #expect(Set(before.map(\.id)) == model.favorites)
        #expect(zip(before, before.dropFirst()).allSatisfy { $0.takenAt >= $1.takenAt })

        let first = try #require(before.first)
        model.toggleFavorite(first.id)
        #expect(model.items(in: group).count == before.count - 1)
        #expect(!model.items(in: group).contains { $0.id == first.id })

        let newest = try #require(model.library.items.first)
        #expect(!model.isFavorite(newest.id), "今天 15:58 的示例默认没收藏")
        model.toggleFavorite(newest.id)
        #expect(model.items(in: group).first?.id == newest.id)
    }

    @Test("收藏跨好几个年份：「我的收藏」里有年份可选")
    func favoritesSpanSeveralYears() {
        let model = makeModel()
        let years = PlacesYears.years(of: model.items(in: model.favoritesGroup), calendar: Fixed.calendar)
        #expect(PlacesYears.offersFilter(years))
    }
}
