import Testing

@testable import ToolPlaces

@Suite("镜头框选")
struct MapFramingTests {
    @Test("没有坐标就没有镜头")
    func empty() {
        #expect(MapFraming.region(for: []) == nil)
    }

    @Test("单个地点用最小跨度，中心就是它")
    func single() throws {
        let region = try #require(MapFraming.region(for: [(22.5, 114.0)]))
        #expect(region.latitude == 22.5)
        #expect(region.longitude == 114.0)
        #expect(region.latitudeSpan == 0.02)
        #expect(region.longitudeSpan == 0.02)
    }

    @Test("多个地点：中心在外框正中，范围向外多留 40%")
    func spread() throws {
        let region = try #require(MapFraming.region(for: [(22.0, 113.0), (23.0, 115.0)]))
        #expect(abs(region.latitude - 22.5) < 1e-9)
        #expect(abs(region.longitude - 114.0) < 1e-9)
        #expect(abs(region.latitudeSpan - 1.4) < 1e-9)
        #expect(abs(region.longitudeSpan - 2.8) < 1e-9)
    }

    @Test("键盘挡住下半屏时：范围拉大一倍，目标落在上半屏的正中")
    func keyboardCoversTheBottomHalf() throws {
        let coordinates = [(22.0, 113.0), (23.0, 115.0)]
        let full = try #require(MapFraming.region(for: coordinates))
        let half = try #require(MapFraming.region(for: coordinates, visibleBottom: 0.5))
        #expect(abs(half.latitudeSpan - full.latitudeSpan * 2) < 1e-9)
        #expect(half.longitudeSpan == full.longitudeSpan)
        // 屏幕顶边的纬度；上半屏的正中在顶边往下四分之一屏高处，那里应当正好是目标的中心纬度。
        let top = half.latitude + half.latitudeSpan / 2
        #expect(abs((top - half.latitudeSpan * 0.25) - 22.5) < 1e-9)
    }

    @Test("上下都有遮挡时，目标落在可见一段的正中")
    func visibleBandIsCentered() throws {
        let coordinates = [(22.0, 113.0), (23.0, 115.0)]
        let region = try #require(MapFraming.region(for: coordinates, visibleTop: 0.14, visibleBottom: 0.52))
        let top = region.latitude + region.latitudeSpan / 2
        let bandCenter = top - region.latitudeSpan * (0.14 + 0.52) / 2
        #expect(abs(bandCenter - 22.5) < 1e-9)
        #expect(abs(region.latitudeSpan - 1.4 / (0.52 - 0.14)) < 1e-9)
    }

    @Test("可见的一段至少留 20%，两头也被夹在屏幕之内")
    func visibleBandIsClamped() throws {
        let coordinates = [(22.0, 113.0), (23.0, 115.0)]
        let thin = try #require(MapFraming.region(for: coordinates, visibleTop: 0.6, visibleBottom: 0.6))
        let floor = try #require(MapFraming.region(for: coordinates, visibleTop: 0.6, visibleBottom: 0.8))
        let huge = try #require(MapFraming.region(for: coordinates, visibleTop: -1, visibleBottom: 3))
        let full = try #require(MapFraming.region(for: coordinates))
        #expect(thin == floor)
        #expect(huge == full)
    }

    @MainActor
    @Test("搜城市：镜头框住该城市的地点，别的城市不在里面")
    func framingFollowsTheQuery() throws {
        let model = PlacesModel(library: Fixed.library(), now: Fixed.now, calendar: Fixed.calendar)
        model.query = "香港"
        let region = try #require(model.framing())
        #expect(abs(region.latitude - 22.28) < 0.05)
        #expect(abs(region.longitude - 114.16) < 0.05)
        #expect(region.latitudeSpan < 0.2, "香港的两处地点相距很近：\(region)")

        model.query = "没有这个地方"
        #expect(model.framing() == nil)
    }
}
