import OneBoxDesign
import SwiftUI

/// PlaceGridPage 是照片列表：点开一个气泡、点右上角的「查看全部」或爱心进来的页面。紧凑等距的正方形网格，顶部只有标题与返回；
/// 条目跨了不止一个年份时，标题栏下面多一排年份的玻璃小按钮（默认「全部」）；选了某一年、这一年又跨了不止一个月份时，再多一排月份按钮。
/// 点任意一格进入详情（全屏覆盖）；关闭时详情的缩略图飞回对应的那一格。
struct PlaceGridPage: View {
    let group: PlaceGroup

    @Environment(PlacesModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// selectedYear 是选中的年份，nil 是「全部」；选中的年份已经不在条目里（在收藏里取消了那一年的最后一张）时按「全部」算。
    @State private var selectedYear: Int?
    /// selectedMonth 是选中年份里的月份，nil 是「全年」；换了年份就清掉。
    @State private var selectedMonth: Int?
    @State private var request: ViewerRequest?
    /// isOpening 是点了一格、正在等照片备好的那一小会儿：这期间再点别的格子不理，免得盖上两层详情。
    @State private var isOpening = false
    /// activeID 是详情此刻正在看的那一张：它在网格里的格子先藏起来，免得飞出去的大图下面还留着一份缩略图。
    @State private var activeID: String?
    @State private var frames = CellFrames()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: 3)
    private static let gap: CGFloat = 2

    var body: some View {
        let all = model.items(in: group)
        let years = PlacesYears.years(of: all)
        let year = PlacesYears.resolve(selectedYear, in: years)
        let months = year.map { PlacesYears.months(of: all, in: $0) } ?? []
        let month = PlacesYears.resolve(selectedMonth, in: months)
        // 详情盖在上面时网格按打开那一刻的样子不动：在详情里取消收藏，不该让后面的格子重排，飞回来的缩略图才找得到家。
        let items = request?.items ?? PlacesYears.filter(all, year: year, month: month)
        ScrollViewReader { proxy in
            ScrollView {
                if items.isEmpty {
                    Text(group.kind == .favorites ? PlacesCopy.noFavorites : PlacesCopy.noItems)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.xxl * 3)
                        .accessibilityIdentifier("places.grid.empty")
                } else {
                    LazyVGrid(columns: columns, spacing: Self.gap) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            Button {
                                open(items, at: index)
                            } label: {
                                MediaCell(item: item, ranges: model.ranges(for: item))
                                    .opacity(activeID == item.id ? 0 : 1)
                            }
                            .buttonStyle(.plain)
                            .onGeometryChange(for: CGRect.self) {
                                $0.frame(in: .global)
                            } action: {
                                frames.set(item.id, $0)
                            }
                            .accessibilityLabel(PlacesCopy.cellLabel(item: item, time: model.timeLabel(of: item)))
                            .accessibilityIdentifier("places.cell.\(item.id)")
                        }
                    }
                }
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: Spacing.sm) {
                    if PlacesYears.offersFilter(years) {
                        PlacesYearBar(years: years, selected: year) { picked in
                            withAnimation(reduceMotion ? nil : Motion.snappy) {
                                selectedYear = picked
                                selectedMonth = nil
                            }
                        }
                    }
                    if PlacesYears.offersFilter(months) {
                        PlacesMonthBar(months: months, selected: month) { picked in
                            withAnimation(reduceMotion ? nil : Motion.snappy) { selectedMonth = picked }
                        }
                    }
                }
                .accessibilityHidden(request != nil)
            }
            // 换了年份或月份，新的一批从头看起，不停在上一批滚到的位置。
            .onChange(of: year) { scrollToTop(proxy, items: items) }
            .onChange(of: month) { scrollToTop(proxy, items: items) }
            .accessibilityIdentifier("places.grid")
            // 详情盖在上面时，后面的网格不该再被读屏或界面测试当成可操作的内容。
            .accessibilityHidden(request != nil)
            .fullScreenCover(item: $request) { request in
                PhotoViewer(
                    items: request.items, startIndex: request.startIndex, sourceFrame: { frames.frame(of: $0) },
                    onIndexChange: { id in
                        activeID = id
                        withAnimation { proxy.scrollTo(id) }
                    },
                    onClose: { close() }
                )
                // 覆盖层自己画背景（拖着往下走时要透出后面的网格），系统的白底要去掉。
                .presentationBackground(.clear)
            }
        }
        .navigationTitle(group.title)
        .toolbarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func scrollToTop(_ proxy: ScrollViewProxy, items: [MediaItem]) {
        guard request == nil, let first = items.first else { return }
        proxy.scrollTo(first.id, anchor: .top)
    }

    /// open 先把照片备好再盖上全屏覆盖：飞出去的第一帧就得是真图，而不是一块空底色。
    /// 大图常常已经在缓存里（或几十毫秒内就画好），那时同步打开；等久了就用网格档起飞，免得点下去没反应。
    /// 视频的封面就是缩略图，网格里已经取过，不用等。
    private func open(_ items: [MediaItem], at index: Int) {
        guard !isOpening, request == nil else { return }
        let item = items[index]
        guard let images = model.images, !item.kind.isVideo, images.cachedFull(item) == nil else {
            present(items, at: index)
            return
        }
        isOpening = true
        Task {
            await images.prepare(item)
            isOpening = false
            present(items, at: index)
        }
    }

    /// present 不带系统的升起动画地盖上全屏覆盖：详情的出现动画由它自己画（缩略图放大成全图）。
    private func present(_ items: [MediaItem], at index: Int) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeID = items[index].id
            request = ViewerRequest(items: items, startIndex: index)
        }
    }

    private func close() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            request = nil
            activeID = nil
        }
    }
}

/// ViewerRequest 是一次「打开详情」：当时网格里的条目与点的是第几个。
struct ViewerRequest: Identifiable {
    let id = UUID()
    let items: [MediaItem]
    let startIndex: Int
}

/// CellFrames 记着网格里每一格此刻在屏幕上的位置，详情关闭时缩略图往那里飞。
/// 它只被读，不驱动界面刷新（滚动时每一格每一帧都在报位置），所以是普通的类、不用 `@Observable`。
@MainActor
final class CellFrames {
    private var frames: [String: CGRect] = [:]

    func set(_ id: String, _ frame: CGRect) { frames[id] = frame }

    func frame(of id: String) -> CGRect? { frames[id] }
}

/// MediaCell 是网格里的一格：正方形、裁满的缩略图；视频在右下角显示白色等宽的时长，底下垫一层很淡的黑色渐变；
/// 搜索命中了视频里的某几段时，最底边多一条细进度条，命中的时间段涂成蓝色。
struct MediaCell: View {
    let item: MediaItem
    /// ranges 是视频里与搜索相符的时间段；照片或没有命中是空数组。
    var ranges: [MatchRange] = []

    /// rangeBarHeight 是命中进度条的粗细；它贴着格子底边，时长字要比平时再抬高一点让开。
    private static let rangeBarHeight: CGFloat = 3

    var body: some View {
        let seconds = item.kind.duration
        let showsRanges = !ranges.isEmpty && seconds != nil
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { PlacesThumb(item: item) }
            .overlay(alignment: .bottomTrailing) {
                if let seconds {
                    Text(PlacesFormat.duration(seconds))
                        .font(.caption.weight(.medium).monospacedDigit())
                        // 格子是固定大小的，时长随字号放大会盖住缩略图，封顶在最大的普通字号。
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(.shade)
                        .padding(.horizontal, 6)
                        .padding(.bottom, showsRanges ? 4 + Self.rangeBarHeight : 4)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 14)
                        .background(
                            LinearGradient(
                                colors: [Token.scrim.opacity(0), Token.scrim.opacity(0.38)], startPoint: .top,
                                endPoint: .bottom)
                        )
                        .onPhoto()
                }
            }
            .overlay(alignment: .bottom) {
                if showsRanges, let seconds {
                    VideoRangeBar(duration: Double(seconds), ranges: ranges)
                        .frame(height: Self.rangeBarHeight)
                        .onPhoto()
                        .accessibilityHidden(true)
                }
            }
            .clipped()
            .contentShape(Rectangle())
    }
}
