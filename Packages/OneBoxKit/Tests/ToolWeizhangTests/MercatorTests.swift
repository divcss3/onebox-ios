import Foundation
import Testing

@testable import ToolWeizhang

/// 逐条对应 Web 的 `components/map/mercator.test.ts`：两端换算同一张地图，点哪里就得是哪里。
struct MercatorTests {
    private let shenzhen = WeizhangLatLng(lat: 22.543096, lng: 114.057865)

    /// close 判断两个数在 10 的 `-digits` 次方内相等，对应 vitest 的 `toBeCloseTo(_, digits)`。
    private func close(_ a: Double, _ b: Double, _ digits: Int) -> Bool {
        abs(a - b) < pow(10, -Double(digits)) / 2
    }

    @Test("赤道与本初子午线落在世界的正中")
    func originIsTheMiddleOfTheWorld() {
        #expect(Mercator.project(WeizhangLatLng(lat: 0, lng: 0), zoom: 0) == MapPixel(x: 128, y: 128))
        #expect(Mercator.project(WeizhangLatLng(lat: 0, lng: 0), zoom: 3) == MapPixel(x: 1024, y: 1024))
    }

    @Test("每放大一级，世界宽一倍")
    func worldDoublesWithEveryLevel() {
        let near = Mercator.project(shenzhen, zoom: 10)
        let nearer = Mercator.project(shenzhen, zoom: 11)

        #expect(close(nearer.x, near.x * 2, 6))
        #expect(close(nearer.y, near.y * 2, 6))
    }

    @Test("换过去再换回来，回到原处")
    func roundTrip() {
        for zoom in [3.0, 12, 17, 18] {
            let back = Mercator.unproject(Mercator.project(shenzhen, zoom: zoom), zoom: zoom)

            #expect(close(back.lat, shenzhen.lat, 9))
            #expect(close(back.lng, shenzhen.lng, 9))
        }
    }

    @Test("屏幕上东是右、北是上")
    func eastIsRightAndNorthIsUp() {
        let east = Mercator.offset(
            from: shenzhen, to: WeizhangLatLng(lat: shenzhen.lat, lng: shenzhen.lng + 0.001), zoom: 17)
        let north = Mercator.offset(
            from: shenzhen, to: WeizhangLatLng(lat: shenzhen.lat + 0.001, lng: shenzhen.lng), zoom: 17)

        #expect(east.x > 0)
        #expect(close(east.y, 0, 6))
        #expect(north.y < 0)
        #expect(close(north.x, 0, 6))
    }

    @Test("一个点对应经度固定的一小份")
    func onePixelIsAFixedFractionOfALongitude() {
        // 缩放 17 时世界宽 256 × 2^17 点，所以 100 点正好是 100 / 33554432 圈。
        let moved = Mercator.shifted(shenzhen, dx: 100, dy: 0, zoom: 17)

        #expect(close(moved.lng - shenzhen.lng, 100 / (256 * pow(2, 17)) * 360, 9))
        #expect(close(moved.lat, shenzhen.lat, 9))
    }

    @Test("移过的中心相对原中心的偏移，就是移的量")
    func offsetOfAShiftedCentreIsTheShift() {
        let moved = Mercator.shifted(shenzhen, dx: -37.5, dy: 81, zoom: 15)
        let offset = Mercator.offset(from: shenzhen, to: moved, zoom: 15)

        #expect(close(offset.x, -37.5, 6))
        #expect(close(offset.y, 81, 6))
    }

    @Test("纬度收在投影能表示的范围里")
    func latitudeStaysInRange() {
        let polar = Mercator.project(WeizhangLatLng(lat: 90, lng: 0), zoom: 5)

        #expect(polar.y.isFinite)
        #expect(polar.y >= 0)
    }

    @Test("世界之内的位置原样放过")
    func clampLeavesAPlaceAlone() {
        #expect(Mercator.clampToWorld(shenzhen) == shenzhen)
    }

    @Test("拖出世界的中心被拉回边上")
    func clampPullsACentreBack() {
        #expect(
            Mercator.clampToWorld(WeizhangLatLng(lat: 90, lng: 200))
                == WeizhangLatLng(lat: 85.0511287798, lng: 180))
        #expect(
            Mercator.clampToWorld(WeizhangLatLng(lat: -91, lng: -181))
                == WeizhangLatLng(lat: -85.0511287798, lng: -180))
    }

    @Test("什么都没动、缩放也没变：中心不动")
    func zoomedAroundDoesNothingWhenNothingMoves() {
        let same = Mercator.zoomedAround(
            shenzhen, zoom: 17, from: MapPixel(x: 80, y: -30), to: MapPixel(x: 80, y: -30), nextZoom: 17)

        #expect(close(same.lat, shenzhen.lat, 9))
        #expect(close(same.lng, shenzhen.lng, 9))
    }

    @Test("缩放不变时顺着手指走：手指向左 30、向下 40，中心往右 30、往上 40")
    func zoomedAroundPansWithTheFingers() {
        let moved = Mercator.zoomedAround(
            shenzhen, zoom: 17, from: MapPixel(x: 50, y: 30), to: MapPixel(x: 20, y: 70), nextZoom: 17)
        let expected = Mercator.shifted(shenzhen, dx: 30, dy: -40, zoom: 17)

        #expect(close(moved.lat, expected.lat, 9))
        #expect(close(moved.lng, expected.lng, 9))
    }

    @Test("不论缩放到几级，锚点下的那个地方仍在锚点下")
    func theAnchorStaysUnderTheFinger() {
        let from = MapPixel(x: 120, y: -80)
        let to = MapPixel(x: 60, y: -20)
        for (zoom, next) in [(17.0, 18.0), (17, 15.5), (12, 17.25), (3, 3.7), (18, 3)] {
            let anchor = Mercator.shifted(shenzhen, dx: from.x, dy: from.y, zoom: zoom)

            let centre = Mercator.zoomedAround(shenzhen, zoom: zoom, from: from, to: to, nextZoom: next)

            let offset = Mercator.offset(from: centre, to: anchor, zoom: next)
            #expect(close(offset.x, to.x, 6), "\(zoom) → \(next)")
            #expect(close(offset.y, to.y, 6), "\(zoom) → \(next)")
        }
    }

    @Test("锚点就是中心且不动时，绕中心缩放")
    func zoomsAboutTheCentre() {
        let centre = Mercator.zoomedAround(shenzhen, zoom: 16, from: .zero, to: .zero, nextZoom: 17.5)

        #expect(close(centre.lat, shenzhen.lat, 9))
        #expect(close(centre.lng, shenzhen.lng, 9))
    }

    @Test("缩放可以是小数：捏合途中并不落在整级上")
    func zoomsThroughAFraction() {
        let half = Mercator.zoomedAround(
            shenzhen, zoom: 17, from: MapPixel(x: 100, y: 0), to: MapPixel(x: 100, y: 0), nextZoom: 17.5)

        // 在中心右边 100 点处放大：中心往那个方向走。
        #expect(half.lng > shenzhen.lng)
        #expect(close(half.lat, shenzhen.lat, 7))
    }
}
