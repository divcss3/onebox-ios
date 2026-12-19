import Foundation
import Observation
import OneBoxCore
import UIKit

/// MapRequest 是向服务器要的一张静态地图：中心（火星坐标）、整数缩放级别与图片的边长。
public struct MapRequest: Sendable, Equatable {
    public let center: WeizhangLatLng
    public let zoom: Int
    public let width: Int
    public let height: Int

    public init(center: WeizhangLatLng, zoom: Int, width: Int, height: Int) {
        self.center = center
        self.zoom = zoom
        self.width = width
        self.height = height
    }

    /// query 是接口的查询参数（中心取六位小数）。
    public var query: [URLQueryItem] {
        WeizhangGeo.mapQuery(center: center, zoom: zoom, width: width, height: height)
    }

    /// key 是这张图的身份：写成查询串之后相同的，就是同一张图（Web 比较的也是图片地址）。
    var key: String { query.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&") }

    public static func == (lhs: MapRequest, rhs: MapRequest) -> Bool { lhs.key == rhs.key }
}

/// MapFrame 是取景框的尺寸（点，取整）。
public struct MapFrame: Sendable, Equatable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// MapPickerModel 是静态地图选点的状态机，逐项对应 Web 的 `components/map/StaticMapPicker.vue`：
/// 用户眼前的视图（中心与缩放，手势进行中随手指实时变化、缩放可以是小数）和要去取的那张图（手势结束才定下来、缩放取整）是两回事；
/// 已显示的旧图按「中心差多少就平移多少、缩放差几级就放大几倍」摆在眼前的视图里，新图取回来再换上去，拖动和缩放时不会闪成空白。
/// 它不碰界面：手势以指针事件的形式递进来（位置是相对取景框中心的偏移），图片经注入的 `Loader` 取。
@MainActor @Observable
public final class MapPickerModel {
    /// Loader 取一张图；取不到（网络、服务器、不是图片）回 nil。
    public typealias Loader = @MainActor (MapRequest) async -> UIImage?

    /// ShownMap 是已经显示的那张图，以及它是以什么为中心、什么缩放、多大要的：图在取景框里的位置都按它推算，不能按「想要的」那张。
    public struct ShownMap {
        public let image: UIImage
        public let request: MapRequest
    }

    /// ImagePlacement 是已显示的图在取景框里的摆法：先按图自己的大小居中放，再绕中心缩放，再平移。
    public struct ImagePlacement: Equatable {
        public let width: Double
        public let height: Double
        public let scale: Double
        public let translation: MapPixel
    }

    /// Direction 是用键盘或读屏软件挪地图的方向。
    public enum Direction: Sendable { case left, right, up, down }

    // 还没有位置时地图停在深圳市民中心附近：用户多半就在这一带，缩小到能看见整个片区，再点选。
    static let defaultCenter = WeizhangLatLng(lat: 22.543096, lng: 114.057865)
    static let defaultZoom = 12
    static let placeZoom = 17
    static let minZoom = 3.0
    static let maxZoom = 18.0
    // 服务器给的静态图的尺寸范围，和服务器端的 mapMinSide、mapMaxWidth、mapMaxHeight、mapMaxArea 是同一组数：
    // 宽、高各有上限，乘起来还有面积上限，超出去整张图都取不到。
    static let minSide = 100
    static let maxWidth = 1680
    static let maxHeight = 1200
    static let maxArea = 500_000
    // 要的图最多比取景框大这么多（百分数）：多出来的一圈让手指一拖就有地图可看，不必等新图。
    // 取景框本身接近面积上限时，余量一档档收掉，直到图装得下。
    static let overscanPercent = 150
    static let overscanStepPercent = 5
    // 图的边长取 32 的倍数：取景框连续变化时，不会每挪一个点就换一张图。
    static let sideStep = 32
    // 取景框量不出尺寸时的假设。
    static let fallbackFrame = MapFrame(width: 640, height: 400)
    // 手指移动不到这个距离算「点」，超过算「拖」；手指按下去会抖。
    static let tapSlop = 8.0

    /// point 是已选定的位置（火星坐标），还没有时为 nil；它也决定地图一开始停在哪里。
    public private(set) var point: WeizhangLatLng?
    /// center 与 zoom 是用户眼前的视图。
    public private(set) var center: WeizhangLatLng
    public private(set) var zoom: Double
    /// request 是要去取的那张图的中心与缩放，手势结束才更新。
    public private(set) var request: (center: WeizhangLatLng, zoom: Int)
    /// pending 是点下去、结果还没回来的位置：先把标记放过去，不让用户觉得没点上。
    public private(set) var pending: WeizhangLatLng?
    public private(set) var shown: ShownMap?
    /// failed 为真：想要的那张图没取回来；重试或换到另一张取回来之后才复位。
    public private(set) var failed = false
    /// attempt 记着点过几次重试：同一张图重取一遍，要和上一次区分开。
    public private(set) var attempt = 0
    public private(set) var frame: MapFrame?

    /// onPick 在用户点选了一个位置时调用（火星坐标，和地图用的同一套）。
    @ObservationIgnored public var onPick: (@MainActor (WeizhangLatLng) -> Void)?

    @ObservationIgnored private let loader: Loader
    @ObservationIgnored private let loadGate = LatestGate()
    @ObservationIgnored private var loadingTag: String?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    // 按着的指针，位置是相对取景框中心的偏移（右和下为正）；按下的先后顺序要记着：前两根决定捏合。
    @ObservationIgnored private var held: [(id: Int, offset: MapPixel)] = []
    // 第一根指针按下的位置，以及这一轮手势有没有拖动过或用过两根手指（有就不是「点」）。
    @ObservationIgnored private var press: (start: MapPixel, moved: Bool)?
    // 手势的起点：视图和手指的位置。手指数变化时重新取，从当前状态接着走，画面不会跳。
    @ObservationIgnored private var gesture: (center: WeizhangLatLng, zoom: Double, from: MapPixel, span: Double)?

    public init(point: WeizhangLatLng? = nil, loader: @escaping Loader) {
        let start = point ?? Self.defaultCenter
        let level = point == nil ? Self.defaultZoom : Self.placeZoom
        self.point = point
        self.loader = loader
        center = start
        zoom = Double(level)
        request = (start, level)
    }

    isolated deinit {
        loadTask?.cancel()
    }

    // MARK: 要的那张图

    /// sideFor 是取景框的一条边留 `percent`% 的余量后要多长。先乘整数再除，不用 1.1 这类小数去乘：
    /// 1600 × 1.1 会得到 1760.0000000000002，边长在恰好整除的地方多跳一档，图就白换一张。
    static func sideFor(_ frameSide: Int, percent: Int, max limit: Int) -> Int {
        let steps = (frameSide * percent + 100 * sideStep - 1) / (100 * sideStep)
        return min(limit, max(minSide, steps * sideStep))
    }

    /// imageSize 是给这个取景框要的图的大小：余量从 `overscanPercent` 起往下收，直到面积不超上限。
    /// 一路收到取景框比图还大也比整张取不到强，并且最小边长保证这个循环一定会停。
    static func imageSize(for box: MapFrame) -> (width: Int, height: Int) {
        var percent = overscanPercent
        while true {
            let width = sideFor(box.width, percent: percent, max: maxWidth)
            let height = sideFor(box.height, percent: percent, max: maxHeight)
            if width * height <= maxArea { return (width, height) }
            percent -= overscanStepPercent
        }
    }

    /// wanted 是现在要的那张图；量出取景框的尺寸之前是 nil：先按假设的尺寸取一张，量完又换一张，第一张就白取了。
    public var wanted: MapRequest? {
        guard let frame else { return nil }
        let size = Self.imageSize(for: frame)
        return MapRequest(center: request.center, zoom: request.zoom, width: size.width, height: size.height)
    }

    /// selected 是标记该放的位置：点下去还没有结果的，优先于已选定的。
    public var selected: WeizhangLatLng? { pending ?? point }

    /// imagePlacement 是已显示的图和眼前视图之间的差：中心差多少就平移多少，缩放差几级就放大几倍。图换成新的之后差为零，不用另外归位。
    public var imagePlacement: ImagePlacement? {
        guard let shown else { return nil }
        let base = shown.request
        let scale = pow(2, zoom - Double(base.zoom))
        let offset = Mercator.offset(from: base.center, to: center, zoom: Double(base.zoom))
        return ImagePlacement(
            width: Double(base.width), height: Double(base.height), scale: scale,
            translation: MapPixel(x: -offset.x * scale, y: -offset.y * scale))
    }

    /// markerOffset 是标记相对取景框中心的偏移：标记属于地点而不是屏幕，位置按眼前的视图算，拖动和缩放时它跟着地图走，大小不变。
    /// 底图还没取回来（或取失败）时也算：位置已经定了，不能等底图。
    public var markerOffset: MapPixel? {
        guard let target = selected else { return nil }
        return Mercator.offset(from: center, to: target, zoom: zoom)
    }

    /// showsLoading 为真：第一张图还没到，也没有失败。
    public var showsLoading: Bool { shown == nil && !failed }

    // MARK: 取景框

    /// frameChanged 记下取景框的尺寸（点）；量不出（零或负）时按假设的尺寸。取景框变大变小（转屏）时，图的尺寸也要跟着换。
    public func frameChanged(width: Double, height: Double) {
        let next = MapFrame(
            width: width > 0 ? Int(width.rounded()) : Self.fallbackFrame.width,
            height: height > 0 ? Int(height.rounded()) : Self.fallbackFrame.height)
        guard frame != next else { return }
        frame = next
        reconcile()
    }

    // MARK: 位置与忙闲

    /// pointChanged 在已选定的位置换了（识别出来的、或点选后查到的）时调用：第一次有位置时拉近到街道，之后保留用户自己调的缩放。
    /// 点选之后查到的位置就在眼前，地图不动，免得一点就跳；只有它落在视野之外（比如换了视频重新识别）才跟过去。
    public func pointChanged(to next: WeizhangLatLng?) {
        let previous = point
        point = next
        pending = nil
        if let next {
            if previous == nil {
                center = next
                zoom = Double(Self.placeZoom)
            } else if inView(next) {
                return
            } else {
                center = next
            }
        } else {
            center = Self.defaultCenter
            zoom = Double(Self.defaultZoom)
        }
        settle()
    }

    /// busyChanged 在「正在查这个位置的信息」结束时调用：不管成不成功，标记都按 `point` 归位（查询失败时 point 不变，标记回到原来的位置）。
    public func busyChanged(to busy: Bool) {
        if !busy { pending = nil }
    }

    private func inView(_ target: WeizhangLatLng) -> Bool {
        let box = frame ?? Self.fallbackFrame
        let offset = Mercator.offset(from: center, to: target, zoom: zoom)
        return abs(offset.x) <= Double(box.width) / 2 && abs(offset.y) <= Double(box.height) / 2
    }

    private func choose(_ target: WeizhangLatLng) {
        pending = target
        onPick?(target)
    }

    // MARK: 视图

    private static func clampZoom(_ value: Double) -> Double { min(maxZoom, max(minZoom, value)) }

    /// settle 把眼前的视图定下来：缩放取整、中心收进世界范围，并去取这个视图的清晰图。
    private func settle() {
        // 与 JavaScript 的 `Math.round` 一样，正好在两级中间的往大的一边取。
        zoom = Self.clampZoom((zoom + 0.5).rounded(.down))
        center = Mercator.clampToWorld(center)
        request = (center, Int(zoom))
        reconcile()
    }

    // MARK: 取图

    /// reconcile 让「已显示的」跟上「想要的」：想要的就是已显示的，什么也不做；正在取的就是它，也不重复取；否则去取。
    /// 取回来的图只认现在要的那张：中途想要的变了，旧的回来也不显示。
    private func reconcile() {
        guard let target = wanted else {
            stopLoading()
            return
        }
        if shown?.request.key == target.key {
            stopLoading()
            return
        }
        let tag = "\(target.key)#\(attempt)"
        guard loadingTag != tag else { return }
        let ticket = loadGate.begin()
        loadingTag = tag
        let loader = loader
        loadTask = Task { [weak self] in
            let image = await loader(target)
            self?.finishLoading(target, image: image, ticket: ticket)
        }
    }

    private func stopLoading() {
        loadGate.invalidate()
        loadTask?.cancel()
        loadTask = nil
        loadingTag = nil
    }

    private func finishLoading(_ target: MapRequest, image: UIImage?, ticket: LatestGate.Ticket) {
        guard loadGate.isCurrent(ticket) else { return }
        loadingTag = nil
        if let image {
            shown = ShownMap(image: image, request: target)
            failed = false
        } else {
            failed = true
        }
    }

    /// retry 重新取想要的那张图（上一次没取回来）。
    public func retry() {
        failed = false
        attempt += 1
        reconcile()
    }

    /// waitForLoad 等在途的取图收场，测试用。
    func waitForLoad() async { await loadTask?.value }

    // MARK: 指针：点选、单指拖动、双指捏合

    private func middle(_ first: MapPixel, _ second: MapPixel?) -> MapPixel {
        guard let second else { return first }
        return MapPixel(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2)
    }

    private func spread(_ first: MapPixel, _ second: MapPixel) -> Double {
        hypot(second.x - first.x, second.y - first.y)
    }

    private var fingers: (first: MapPixel, second: MapPixel?)? {
        guard let first = held.first else { return nil }
        return (first.offset, held.count > 1 ? held[1].offset : nil)
    }

    private func rebase() {
        guard let fingers else {
            gesture = nil
            return
        }
        gesture = (
            center, zoom, middle(fingers.first, fingers.second),
            fingers.second.map { spread(fingers.first, $0) } ?? 0
        )
    }

    /// follow：单指时起点处的地点跟着手指走；双指时两指中点处的地点跟着中点走，间距之比决定缩放。
    private func follow() {
        guard let fingers, let gesture else { return }
        var next = gesture.zoom
        if let second = fingers.second, gesture.span > 0 {
            next = Self.clampZoom(gesture.zoom + log2(spread(fingers.first, second) / gesture.span))
        }
        center = Mercator.zoomedAround(
            gesture.center, zoom: gesture.zoom, from: gesture.from, to: middle(fingers.first, fingers.second),
            nextZoom: next)
        zoom = next
    }

    /// pointerDown 是一根手指按下；`offset` 是它相对取景框中心的位置（右和下为正）。
    public func pointerDown(id: Int, at offset: MapPixel) {
        if let index = held.firstIndex(where: { $0.id == id }) {
            held[index].offset = offset
        } else {
            held.append((id, offset))
        }
        if held.count == 1 {
            press = (offset, false)
        } else if press != nil {
            press?.moved = true
        }
        rebase()
    }

    /// pointerMoved 是一根手指移动；没按着的指针（悬停）不管。
    public func pointerMoved(id: Int, to offset: MapPixel) {
        guard let index = held.firstIndex(where: { $0.id == id }) else { return }
        held[index].offset = offset
        if let current = press, !current.moved,
            hypot(offset.x - current.start.x, offset.y - current.start.y) >= Self.tapSlop
        {
            press?.moved = true
        }
        if press?.moved == true { follow() }
    }

    /// pointerUp 是一根手指抬起：还有别的手指按着就接着走，不选点也不跳；最后一根抬起，拖过的定下视图，没拖过的就是点选。
    public func pointerUp(id: Int, at offset: MapPixel) {
        guard remove(id) else { return }
        if !held.isEmpty {
            rebase()
            return
        }
        let finished = press
        press = nil
        gesture = nil
        guard let finished else { return }
        if finished.moved {
            settle()
            return
        }
        choose(Mercator.shifted(center, dx: offset.x, dy: offset.y, zoom: zoom))
    }

    /// pointerCancelled 是系统把触摸收走了：停在原地，不选点。
    public func pointerCancelled(id: Int) {
        guard remove(id) else { return }
        if !held.isEmpty {
            rebase()
            return
        }
        press = nil
        gesture = nil
        settle()
    }

    private func remove(_ id: Int) -> Bool {
        guard let index = held.firstIndex(where: { $0.id == id }) else { return false }
        held.remove(at: index)
        return true
    }

    // MARK: 读屏软件与外接键盘：挪、缩放、选中心

    /// nudge 把地图往某个方向挪取景框的四分之一。
    public func nudge(_ direction: Direction) {
        let box = frame ?? Self.fallbackFrame
        let stepX = Double(box.width) / 4
        let stepY = Double(box.height) / 4
        let (dx, dy): (Double, Double) =
            switch direction {
            case .left: (-stepX, 0)
            case .right: (stepX, 0)
            case .up: (0, -stepY)
            case .down: (0, stepY)
            }
        center = Mercator.shifted(center, dx: dx, dy: dy, zoom: zoom)
        settle()
    }

    /// zoomStep 放大或缩小整整一级（`delta` 为正放大）。
    public func zoomStep(_ delta: Int) {
        zoom = (zoom + 0.5).rounded(.down) + Double(delta)
        settle()
    }

    /// chooseCenter 选取地图中心的位置。
    public func chooseCenter() {
        choose(center)
    }
}
