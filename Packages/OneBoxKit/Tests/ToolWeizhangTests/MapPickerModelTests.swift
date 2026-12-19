import Foundation
import Testing
import UIKit

@testable import ToolWeizhang

/// MapLoaderRig 是假的地图服务器：记下每一次要的图，按剧本回图、失败或等门开了再回。规则同 `ScriptedGrabber`。
@MainActor
final class MapLoaderRig {
    enum Outcome {
        case image
        case failure
        /// gated 要等门开了才回；门口的等待不响应取消：模拟「请求已发出、答复迟到」。
        case gated(Latch, UIImage?)
    }

    static let picture = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }

    private(set) var requests: [MapRequest] = []
    private var outcomes: [Outcome]

    init(_ outcomes: [Outcome] = [.image]) { self.outcomes = outcomes }

    func script(_ outcomes: [Outcome]) { self.outcomes = outcomes }

    var loader: MapPickerModel.Loader {
        { [self] request in await load(request) }
    }

    private func load(_ request: MapRequest) async -> UIImage? {
        requests.append(request)
        let outcome = outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
        switch outcome {
        case .image: return Self.picture
        case .failure: return nil
        case .gated(let latch, let image):
            await latch.wait()
            return image
        }
    }
}

/// close 判断两个数在 10 的 `-digits` 次方内相等，对应 vitest 的 `toBeCloseTo(_, digits)`。
func close(_ a: Double, _ b: Double, _ digits: Int) -> Bool {
    abs(a - b) < pow(10, -Double(digits)) / 2
}

/// 逐条对应 Web `StaticMapPicker.test.ts` 里不依赖浏览器的那些：想要哪张图、点选、拖动、捏合、取图失败与重试。
/// 浏览器独有的（鼠标右键、滚轮、`setPointerCapture`）iOS 上没有对应物，不翻。
@MainActor
struct MapPickerModelTests {
    private let shenzhen = WeizhangLatLng(lat: 22.5402, lng: 114.0637)

    /// loaded 造一个已经取到第一张图的选点器：取景框 400 × 500。
    private func loaded(
        point: WeizhangLatLng? = WeizhangLatLng(lat: 22.5402, lng: 114.0637), rig: MapLoaderRig = MapLoaderRig(),
        frame: (Double, Double) = (400, 500)
    ) async -> (MapPickerModel, MapLoaderRig) {
        let model = MapPickerModel(point: point, loader: rig.loader)
        model.frameChanged(width: frame.0, height: frame.1)
        await model.waitForLoad()
        return (model, rig)
    }

    private func tap(_ model: MapPickerModel, _ x: Double, _ y: Double) {
        model.pointerDown(id: 1, at: MapPixel(x: x, y: y))
        model.pointerUp(id: 1, at: MapPixel(x: x, y: y))
    }

    // MARK: 想要的那张图

    @Test("以位置为中心，缩到能看清街道")
    func asksForTheMapCentredOnThePlace() async throws {
        let (_, rig) = await loaded()

        let request = try #require(rig.requests.first)
        #expect(request.zoom == 17)
        #expect(request.query.first { $0.name == "lat" }?.value == "22.5402")
        #expect(request.query.first { $0.name == "lng" }?.value == "114.0637")
    }

    @Test("还没有位置时停在城市这一级")
    func startsOnTheCity() async {
        let (_, rig) = await loaded(point: nil)

        #expect(rig.requests.first?.zoom == 12)
    }

    @Test("要的图比取景框大一圈，拖动时下一张图到之前也有地图可看")
    func askedMapIsBiggerThanTheFrame() async {
        let (_, rig) = await loaded()

        // 400 × 1.5 = 600，按 32 向上取整是 608；500 × 1.5 = 750 向上取整是 768；乘起来 46.7 万，没超过面积上限。
        #expect(rig.requests.first?.width == 608)
        #expect(rig.requests.first?.height == 768)
    }

    @Test("取景框撑满整张卡片时，图面积超了上限，就少留一点余量，但图仍盖得住取景框")
    func givesUpSpareMapToStayWithinTheAreaLimit() async {
        let (_, rig) = await loaded(frame: (812, 544))

        #expect(rig.requests.first?.width == 864)
        #expect(rig.requests.first?.height == 576)
    }

    @Test("不论取景框多大，要的图都在服务器给的尺寸范围里")
    func staysWithinTheServerLimits() async throws {
        for frame in [(40.0, 30.0), (812, 544), (3000, 2000), (1680, 100)] {
            let (_, rig) = await loaded(frame: frame)
            let request = try #require(rig.requests.first)

            #expect((100...1680).contains(request.width), "\(frame)")
            #expect((100...1200).contains(request.height), "\(frame)")
            #expect(request.width * request.height <= 500_000, "\(frame)")
        }
    }

    @Test("取景框很小时要最小的图")
    func asksForTheSmallestMap() async {
        let (_, rig) = await loaded(frame: (40, 30))

        #expect(rig.requests.first?.width == 100)
        #expect(rig.requests.first?.height == 100)
    }

    @Test("量出取景框的尺寸之前不取图，量出之后只取一张：先取一张又换掉就白取了")
    func asksOnlyOnceTheFrameHasASize() async {
        let rig = MapLoaderRig()
        let model = MapPickerModel(point: shenzhen, loader: rig.loader)
        await settle()
        #expect(rig.requests.isEmpty)
        #expect(model.wanted == nil)

        model.frameChanged(width: 400, height: 500)
        await model.waitForLoad()

        #expect(rig.requests.count == 1)
    }

    @Test("取景框变大（比如手机转屏）就要更大的图；量不出尺寸（零）时按假设的尺寸")
    func asksForABiggerOneWhenTheFrameGrows() async {
        let (model, rig) = await loaded()
        #expect(rig.requests.last?.width == 608)

        model.frameChanged(width: 560, height: 500)
        await model.waitForLoad()

        #expect(rig.requests.last?.width == 736)
        // 640 × 400 的假设尺寸：150% 的余量面积超了上限，收到 135% 才装得下。
        #expect(MapPickerModel.imageSize(for: MapFrame(width: 640, height: 400)) == (width: 864, height: 544))
        let unmeasured = MapPickerModel(point: nil, loader: rig.loader)
        unmeasured.frameChanged(width: 0, height: 0)
        #expect(unmeasured.frame == MapFrame(width: 640, height: 400))
    }

    @Test("取到之后显示出来，标记落在位置上")
    func showsTheMapWithTheMarkerOnThePlace() async throws {
        let (model, _) = await loaded()

        #expect(model.shown != nil)
        #expect(model.showsLoading == false)
        let placement = try #require(model.imagePlacement)
        #expect(placement.width == 608 && placement.height == 768)
        #expect(placement.scale == 1)
        #expect(close(placement.translation.x, 0, 9) && close(placement.translation.y, 0, 9))
        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 0, 6) && close(marker.y, 0, 6))
    }

    @Test("第一张图到之前显示「正在加载」，但标记已经落在位置上")
    func loadingBeforeTheFirstMap() async throws {
        let latch = Latch()
        let rig = MapLoaderRig([.gated(latch, MapLoaderRig.picture)])
        let model = MapPickerModel(point: shenzhen, loader: rig.loader)
        model.frameChanged(width: 400, height: 500)
        await settle()

        #expect(model.showsLoading)
        // 位置已经定了，不能等底图：标记先画在取景框正中。
        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 0, 6) && close(marker.y, 0, 6))
        #expect(model.imagePlacement == nil)

        await latch.open()
        await model.waitForLoad()
        #expect(!model.showsLoading)
    }

    // MARK: 点选

    @Test("点一下报出点中的位置，由它在取景框里的位置换算")
    func tapReportsTheTappedPoint() async throws {
        let (model, _) = await loaded()
        var picked: [WeizhangLatLng] = []
        model.onPick = { picked.append($0) }

        // 中心右边 100、下边 50。
        tap(model, 100, 50)

        let expected = Mercator.shifted(shenzhen, dx: 100, dy: 50, zoom: 17)
        let point = try #require(picked.first)
        #expect(picked.count == 1)
        #expect(close(point.lat, expected.lat, 9) && close(point.lng, expected.lng, 9))
    }

    @Test("点下去，标记立刻放到手指的位置，地图不动，也不去要新图")
    func tapMovesTheMarkerButNotTheMap() async throws {
        let (model, rig) = await loaded()

        tap(model, 100, 50)

        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 100, 1) && close(marker.y, 50, 1))
        #expect(try #require(model.imagePlacement).scale == 1)
        #expect(close(try #require(model.imagePlacement).translation.x, 0, 9))
        #expect(rig.requests.count == 1)
    }

    @Test("服务器答复的正是点中的位置（取到六位小数）时，不再要另一张图，标记也不动")
    func answerForTheTappedPointDoesNotReload() async throws {
        let (model, rig) = await loaded()
        var tapped: WeizhangLatLng?
        model.onPick = { tapped = $0 }
        tap(model, 100, 50)
        let point = try #require(tapped)

        model.pointChanged(
            to: WeizhangLatLng(lat: (point.lat * 1e6).rounded() / 1e6, lng: (point.lng * 1e6).rounded() / 1e6))
        await model.waitForLoad()

        #expect(rig.requests.count == 1)
        #expect(close(try #require(model.markerOffset).x, 100, 1))
    }

    @Test("手指的轻微抖动算点，超过的算拖，拖不选点")
    func smallMovementIsATapAndLargeOneIsADrag() async {
        let (shaky, _) = await loaded()
        var shakyPicks = 0
        shaky.onPick = { _ in shakyPicks += 1 }
        shaky.pointerDown(id: 1, at: .zero)
        shaky.pointerMoved(id: 1, to: MapPixel(x: 6, y: 5))
        shaky.pointerUp(id: 1, at: MapPixel(x: 6, y: 5))
        #expect(shakyPicks == 1)

        let (dragged, _) = await loaded()
        var draggedPicks = 0
        dragged.onPick = { _ in draggedPicks += 1 }
        dragged.pointerDown(id: 1, at: .zero)
        dragged.pointerMoved(id: 1, to: MapPixel(x: 12, y: 0))
        dragged.pointerUp(id: 1, at: MapPixel(x: 12, y: 0))
        #expect(draggedPicks == 0)
    }

    @Test("没按着的指针移过地图什么也不报，地图不动")
    func hoveringDoesNothing() async throws {
        let (model, _) = await loaded()
        var picks = 0
        model.onPick = { _ in picks += 1 }

        model.pointerMoved(id: 1, to: MapPixel(x: 80, y: 80))
        model.pointerUp(id: 1, at: MapPixel(x: 80, y: 80))

        #expect(picks == 0)
        #expect(try #require(model.imagePlacement).scale == 1)
        #expect(close(try #require(model.imagePlacement).translation.x, 0, 9))
    }

    @Test("查完地址（不论成不成功），位置没变，标记回到原来的位置")
    func markerReturnsWhenBusyEnds() async throws {
        let (model, _) = await loaded()
        tap(model, 100, 50)
        model.busyChanged(to: true)

        model.busyChanged(to: false)

        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 0, 6) && close(marker.y, 0, 6))
    }

    // MARK: 位置换了

    @Test("服务器找到的位置在别处，地图就过去")
    func goesToThePlaceTheServerFound() async throws {
        let (model, rig) = await loaded()

        model.pointChanged(to: WeizhangLatLng(lat: 22.6, lng: 114.2))
        await model.waitForLoad()

        let request = try #require(rig.requests.last)
        #expect(request.center == WeizhangLatLng(lat: 22.6, lng: 114.2))
        #expect(request.zoom == 17)
    }

    @Test("位置已经在视野里，地图原地不动，免得一点就跳")
    func staysWhenThePlaceIsInView() async throws {
        let (model, rig) = await loaded()
        let inView = Mercator.shifted(shenzhen, dx: 120, dy: -90, zoom: 17)

        model.pointChanged(to: inView)
        await model.waitForLoad()

        #expect(rig.requests.count == 1)
        #expect(try #require(model.imagePlacement).scale == 1)
        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 120, 1) && close(marker.y, -90, 1))
    }

    @Test("第一次有位置时拉近到街道，之后保留用户自己调的缩放")
    func comesCloserOnlyTheFirstTime() async throws {
        let (model, rig) = await loaded(point: nil)
        #expect(rig.requests.last?.zoom == 12)

        model.pointChanged(to: shenzhen)
        await model.waitForLoad()
        #expect(rig.requests.last?.zoom == 17)
        #expect(rig.requests.last?.center == shenzhen)

        model.zoomStep(-1)
        await model.waitForLoad()
        model.pointChanged(to: WeizhangLatLng(lat: 22.6, lng: 114.2))
        await model.waitForLoad()

        #expect(rig.requests.last?.zoom == 16)
        #expect(rig.requests.last?.center == WeizhangLatLng(lat: 22.6, lng: 114.2))
    }

    @Test("位置被拿掉，回到城市")
    func goesBackToTheCity() async {
        let (model, rig) = await loaded()

        model.pointChanged(to: nil)
        await model.waitForLoad()

        #expect(rig.requests.last?.zoom == 12)
        #expect(rig.requests.last?.center == WeizhangLatLng(lat: 22.543096, lng: 114.057865))
        #expect(model.markerOffset == nil)
    }

    // MARK: 拖动

    @Test("拖动时地图跟着手指走，此刻什么也不要")
    func dragFollowsTheFinger() async throws {
        let (model, rig) = await loaded()

        model.pointerDown(id: 1, at: .zero)
        model.pointerMoved(id: 1, to: MapPixel(x: 30, y: 40))

        let placement = try #require(model.imagePlacement)
        #expect(close(placement.translation.x, 30, 6) && close(placement.translation.y, 40, 6))
        #expect(placement.scale == 1)
        #expect(rig.requests.count == 1)
    }

    @Test("标记属于地点而不是屏幕：拖动时它跟着地图走")
    func markerGoesWithTheMapWhileDragging() async throws {
        let (model, _) = await loaded()

        model.pointerDown(id: 1, at: .zero)
        model.pointerMoved(id: 1, to: MapPixel(x: 30, y: 40))

        let marker = try #require(model.markerOffset)
        #expect(close(marker.x, 30, 6) && close(marker.y, 40, 6))
    }

    @Test("手指抬起才去要手指停下处的地图，等它到之前旧图还留着")
    func asksOnlyOnLiftingAndKeepsTheOldMapMeanwhile() async throws {
        let latch = Latch()
        let rig = MapLoaderRig([.image, .gated(latch, MapLoaderRig.picture)])
        let (model, _) = await loaded(rig: rig)
        model.pointerDown(id: 1, at: .zero)
        model.pointerMoved(id: 1, to: MapPixel(x: 30, y: 40))
        model.pointerUp(id: 1, at: MapPixel(x: 30, y: 40))
        await settle()

        #expect(rig.requests.count == 2)
        let expected = Mercator.shifted(shenzhen, dx: -30, dy: -40, zoom: 17)
        #expect(close(try #require(rig.requests.last).center.lat, expected.lat, 6))
        // 新图还没到：旧图留着，只是按眼前的视图摆。
        #expect(model.shown?.request.center == shenzhen)
        #expect(close(try #require(model.imagePlacement).translation.x, 30, 6))

        await latch.open()
        await model.waitForLoad()
        #expect(close(try #require(model.shown).request.center.lat, expected.lat, 6))
        #expect(close(try #require(model.imagePlacement).translation.x, 0, 6))
    }

    @Test("系统把触摸收走了：停在原地，不选点")
    func cancelledTouchPicksNothing() async {
        let (model, rig) = await loaded()
        var picks = 0
        model.onPick = { _ in picks += 1 }

        model.pointerDown(id: 1, at: .zero)
        model.pointerMoved(id: 1, to: MapPixel(x: 30, y: 40))
        model.pointerCancelled(id: 1)
        await model.waitForLoad()

        #expect(picks == 0)
        #expect(rig.requests.count == 2)
    }

    @Test("不会拖出世界的尽头：服务器不收那样的坐标")
    func doesNotRunOffTheEndOfTheWorld() async throws {
        let (model, rig) = await loaded()

        model.pointerDown(id: 1, at: .zero)
        model.pointerMoved(id: 1, to: MapPixel(x: 0, y: 4_000_000_000))
        model.pointerUp(id: 1, at: MapPixel(x: 0, y: 4_000_000_000))
        await model.waitForLoad()

        let request = try #require(rig.requests.last)
        #expect(abs(request.center.lat) <= 85.0511287798)
        #expect(abs(request.center.lng) <= 180)
    }

    // MARK: 捏合

    private func pinch(_ model: MapPickerModel, from: (Double, Double), to: (Double, Double)) {
        model.pointerDown(id: 1, at: MapPixel(x: -from.0, y: 0))
        model.pointerDown(id: 2, at: MapPixel(x: from.0, y: 0))
        model.pointerMoved(id: 1, to: MapPixel(x: -to.0, y: 0))
        model.pointerMoved(id: 2, to: MapPixel(x: to.0, y: 0))
    }

    @Test("两指张开，旧图跟着放大，抬起才去要清晰的那张")
    func spreadingZoomsTheOldMapAndAsksOnLifting() async throws {
        let (model, rig) = await loaded()
        model.zoomStep(-2)
        await model.waitForLoad()
        let before = rig.requests.count

        pinch(model, from: (50, 0), to: (100, 0))

        #expect(close(model.zoom, 16, 6))
        #expect(close(try #require(model.imagePlacement).scale, 2, 6))
        #expect(rig.requests.count == before)

        model.pointerUp(id: 2, at: MapPixel(x: 100, y: 0))
        model.pointerUp(id: 1, at: MapPixel(x: -100, y: 0))
        await model.waitForLoad()
        #expect(rig.requests.count == before + 1)
        #expect(rig.requests.last?.zoom == 16)
    }

    @Test("两指合拢，缩小")
    func pinchingTogetherZoomsOut() async {
        let (model, _) = await loaded()

        pinch(model, from: (100, 0), to: (50, 0))

        #expect(close(model.zoom, 16, 6))
    }

    @Test("抬起时落在两级之间，取最近的一级")
    func roundsToTheNearestLevelOnLifting() async {
        let (up, upRig) = await loaded()
        up.zoomStep(-1)
        await up.waitForLoad()
        pinch(up, from: (100, 0), to: (150, 0))  // +0.585 级 → 16.585
        up.pointerUp(id: 2, at: .zero)
        up.pointerUp(id: 1, at: .zero)
        await up.waitForLoad()
        #expect(upRig.requests.last?.zoom == 17)

        let (down, downRig) = await loaded()
        down.zoomStep(-1)
        await down.waitForLoad()
        pinch(down, from: (100, 0), to: (120, 0))  // +0.263 级 → 16.263
        down.pointerUp(id: 2, at: .zero)
        down.pointerUp(id: 1, at: .zero)
        await down.waitForLoad()
        #expect(downRig.requests.last?.zoom == 16)
    }

    @Test("两指中点处的地点始终在两指之间，不论它们去哪")
    func thePlaceBetweenTheFingersStaysBetweenThem() async throws {
        let (model, _) = await loaded()
        model.zoomStep(-3)
        await model.waitForLoad()
        let startZoom = model.zoom
        let first = MapPixel(x: -60, y: 10)
        let second = MapPixel(x: 40, y: 30)
        let anchor = Mercator.shifted(model.center, dx: -10, dy: 20, zoom: startZoom)

        model.pointerDown(id: 1, at: first)
        model.pointerDown(id: 2, at: second)
        model.pointerMoved(id: 1, to: MapPixel(x: -100, y: 50))
        model.pointerMoved(id: 2, to: MapPixel(x: 60, y: 90))

        let offset = Mercator.offset(from: model.center, to: anchor, zoom: model.zoom)
        #expect(close(offset.x, -20, 5) && close(offset.y, 70, 5))
        #expect(model.zoom != startZoom)
    }

    @Test("两指一起移动，地图跟着移")
    func bothFingersMovingTogetherMoveTheMap() async throws {
        let (model, _) = await loaded()
        let start = model.zoom

        model.pointerDown(id: 1, at: MapPixel(x: -50, y: 0))
        model.pointerDown(id: 2, at: MapPixel(x: 50, y: 0))
        model.pointerMoved(id: 1, to: MapPixel(x: -20, y: 40))
        model.pointerMoved(id: 2, to: MapPixel(x: 80, y: 40))

        #expect(close(model.zoom, start, 9))
        #expect(close(try #require(model.imagePlacement).translation.x, 30, 5))
        #expect(close(try #require(model.imagePlacement).translation.y, 40, 5))
    }

    @Test("不会缩到地图有的级别之外")
    func neverGoesBeyondTheLevelsTheMapsHave() async {
        let (model, _) = await loaded()

        pinch(model, from: (1, 0), to: (1000, 0))
        #expect(model.zoom == 18)

        pinch(model, from: (100_000, 0), to: (1, 0))
        #expect(model.zoom == 3)
    }

    @Test("一指抬起，另一指接着走：不选点，也不跳")
    func goesOnWithTheFingerThatIsLeft() async {
        let (model, _) = await loaded()
        var picks = 0
        model.onPick = { _ in picks += 1 }
        model.pointerDown(id: 1, at: MapPixel(x: -50, y: 0))
        model.pointerDown(id: 2, at: MapPixel(x: 50, y: 0))
        model.pointerMoved(id: 2, to: MapPixel(x: 80, y: 0))
        let centre = model.center
        let zoom = model.zoom

        model.pointerUp(id: 2, at: MapPixel(x: 80, y: 0))

        #expect(model.center == centre)
        #expect(model.zoom == zoom)
        model.pointerMoved(id: 1, to: MapPixel(x: -40, y: 0))
        model.pointerUp(id: 1, at: MapPixel(x: -40, y: 0))
        #expect(picks == 0)
    }

    // MARK: 取图失败

    @Test("取不到图：提示失败，点「重试」再要一次")
    func retryAsksAgain() async {
        let rig = MapLoaderRig([.failure, .image])
        let (model, _) = await loaded(rig: rig)
        #expect(model.failed)
        #expect(model.shown == nil)
        #expect(!model.showsLoading)

        model.retry()
        await model.waitForLoad()

        #expect(!model.failed)
        #expect(model.shown != nil)
        #expect(rig.requests.count == 2)
        #expect(rig.requests[0] == rig.requests[1])
    }

    @Test("已经有图时失败，旧图留着，用户还能接着用")
    func laterFailureKeepsTheOldMap() async {
        let rig = MapLoaderRig([.image, .failure])
        let (model, _) = await loaded(rig: rig)

        model.nudge(.right)
        await model.waitForLoad()

        #expect(model.failed)
        #expect(model.shown != nil)
    }

    @Test("不再要的那张图晚到了，不当成已显示的")
    func ignoresTheLoadOfAMapItNoLongerWants() async throws {
        let latch = Latch()
        let rig = MapLoaderRig([.gated(latch, MapLoaderRig.picture), .image])
        let model = MapPickerModel(point: shenzhen, loader: rig.loader)
        model.frameChanged(width: 400, height: 500)
        await settle()
        model.frameChanged(width: 560, height: 500)
        await settle()

        await latch.open()
        await settle()
        await model.waitForLoad()

        #expect(rig.requests.count == 2)
        #expect(try #require(model.shown).request.width == 736)
    }

    @Test("不再要的那张图失败了也不算数")
    func ignoresTheFailureOfAMapItNoLongerWants() async {
        let latch = Latch()
        let rig = MapLoaderRig([.gated(latch, nil), .image])
        let model = MapPickerModel(point: shenzhen, loader: rig.loader)
        model.frameChanged(width: 400, height: 500)
        await settle()
        model.frameChanged(width: 560, height: 500)
        await model.waitForLoad()

        await latch.open()
        await settle()

        #expect(!model.failed)
        #expect(model.shown != nil)
    }

    // MARK: 读屏软件与外接键盘

    @Test("每次往一个方向挪取景框的四分之一")
    func nudgeMovesAQuarterOfTheFrame() async {
        let (model, rig) = await loaded()

        model.nudge(.right)
        await model.waitForLoad()
        #expect(rig.requests.last?.center == Mercator.shifted(shenzhen, dx: 100, dy: 0, zoom: 17))

        model.nudge(.up)
        await model.waitForLoad()
        let up = Mercator.shifted(Mercator.shifted(shenzhen, dx: 100, dy: 0, zoom: 17), dx: 0, dy: -125, zoom: 17)
        #expect(rig.requests.last?.center == up)
    }

    @Test("放大缩小整整一级，选取地图中心")
    func zoomStepsAndChoosingTheCentre() async {
        let (model, rig) = await loaded()
        var picked: WeizhangLatLng?
        model.onPick = { picked = $0 }

        model.zoomStep(-1)
        await model.waitForLoad()
        #expect(rig.requests.last?.zoom == 16)
        model.zoomStep(2)
        await model.waitForLoad()
        #expect(rig.requests.last?.zoom == 18)
        model.zoomStep(1)
        #expect(model.zoom == 18)

        model.chooseCenter()
        #expect(picked == model.center)
        #expect(model.pending == model.center)
    }
}
