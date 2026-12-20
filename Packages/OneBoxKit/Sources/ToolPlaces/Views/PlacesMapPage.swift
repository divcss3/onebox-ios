import MapKit
import OneBoxDesign
import SwiftUI
import UIKit

/// PlacesMapPage 是「地点」页的主画布：Apple 地图铺满全屏，上面是照片气泡；系统导航栏藏起来，
/// 只有状态栏那一条是向下渐隐的模糊（`PlacesTopBlur`），返回键与右上角的操作按钮自己画在顶部安全区里。
/// 四枚悬浮按钮：右上角是「我的收藏」，搜到东西时它左边多出「查看全部」，两枚合成一组；
/// 右下角自下而上是搜索与定位。左下角什么也不放（地图自带的「法律信息」是 MapKit 的版权标注，去不掉）。
/// 影像库还在读、读失败、或者里面一张带位置的照片也没有时，不画地图，换成对应的提示。
struct PlacesMapPage: View {
    /// locator 取「我现在在哪」：真机是系统定位，夹具模式是写死的位置。
    let locator: PlacesLocator

    @Environment(PlacesModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// dismiss 用来点自绘的返回键退回上一页（地图页把系统导航栏藏起来了，返回键与爱心都自己画）。
    @Environment(\.dismiss) private var dismiss

    @State private var position = MapCameraPosition.region(PlacesMapDefaults.initialRegion)
    @State private var viewport = PlacesMapDefaults.initialViewport
    @State private var searchExpanded = false
    @State private var keyboardUp = false
    @FocusState private var searchFocused: Bool
    /// destination 是正在推入的页面；点气泡、「查看全部」与爱心都经 `open`，在这里统一先收键盘。
    @State private var destination: PlacesRoute?
    /// framedAll 记着进来之后有没有把镜头摆到框住全部照片的位置：只摆一次，之后镜头归用户。
    @State private var framedAll = false
    /// framedQuery 是镜头已经为哪一句搜索词摆过：从列表页返回时同一句搜索词不再把镜头抢回去。
    @State private var framedQuery: String?
    /// currentRegion 是镜头此刻框住的范围，每次镜头停下来记一次。
    @State private var currentRegion: MKCoordinateRegion?
    /// regionBeforeSearch 是这一轮搜索把镜头挪走之前的范围：搜索清空或收起时飞回去，
    /// 否则镜头停在命中的那一处，其余的气泡都在视野外，看上去像是照片不见了。
    @State private var regionBeforeSearch: MKCoordinateRegion?

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                statusPage {
                    LoadingPlaceholder()
                        .accessibilityIdentifier("places.loading")
                }
            case .failed(let message):
                statusPage {
                    InlineAlert(title: PlacesCopy.loadFailureTitle, message: message) {
                        Task { await model.retry() }
                    }
                    .accessibilityIdentifier("places.failure")
                }
            case .loaded(let library) where library.items.isEmpty:
                statusPage {
                    EmptyState(
                        systemImage: "photo.on.rectangle.angled", title: PlacesCopy.emptyLibraryTitle,
                        message: PlacesCopy.emptyLibraryDetail
                    )
                    .accessibilityIdentifier("places.empty")
                }
            case .loaded:
                canvas
            }
        }
        .toolbar(.hidden, for: .tabBar)
        // 地图页不要标题：外壳按应用名放的标题在这里只会盖在地图上。
        .toolbar(removing: .title)
        // 推入的页面挂在外壳的导航栈上、不在这一页的视图树里，这一页设的环境值传不过去，要再设一次。
        .navigationDestination(item: $destination) { route in
            switch route {
            case .group(let group): PlaceGridPage(group: group).environment(model)
            }
        }
    }

    /// statusPage 把读取中、失败与空库的提示放在页面中央；这时没有地图，也就没有悬浮按钮。
    private func statusPage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxl * 2)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Token.canvas)
    }

    private var canvas: some View {
        let clusters = model.clusters(in: viewport)
        return ZStack(alignment: .bottom) {
            map(clusters)
            // 地图页藏起系统导航栏、自己画返回键与右上角的操作按钮：iOS 27 上 Map 会让导航栏垫一整块硬底，
            // 隔离不掉，藏掉整条栏才真的露出地图，状态栏那一条只留地图自己的 `PlacesTopBlur` 渐进模糊。
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    backButton
                    Spacer(minLength: Spacing.sm)
                    PlacesTopActions(results: model.resultsGroup, favorites: model.favoritesGroup, open: open)
                }
                .padding(.horizontal, Spacing.lg)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Spacer(minLength: 0)
            }
            VStack(alignment: .trailing, spacing: Spacing.md) {
                banner(hasClusters: !clusters.isEmpty)
                locateButton
                PlacesSearchBar(
                    query: Binding(get: { model.query }, set: { model.setQuery($0) }), expanded: $searchExpanded,
                    focused: $searchFocused,
                    onSubmit: {
                        keyboardUp = false
                        flyToMatches()
                    })
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.sm)
            .animation(reduceMotion ? nil : Motion.snappy, value: clusters.isEmpty)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: frameAllIfNeeded)
        // 边打字边筛：停一小会儿（等输入告一段落）再去问服务器、把镜头摆到框住命中地点的位置，免得地图上看起来什么也没有。
        .task(id: model.query) {
            guard model.isSearching else {
                framedQuery = nil
                if let saved = regionBeforeSearch {
                    regionBeforeSearch = nil
                    animate(to: saved)
                }
                return
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await model.runSearch()
            guard !Task.isCancelled, framedQuery != model.query else { return }
            framedQuery = model.query
            flyToMatches()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }

    /// banner 是搜索框上方的一行提示：正在问服务器、服务器答不上来（带它的原话）、或者什么也没搜到。
    @ViewBuilder private func banner(hasClusters: Bool) -> some View {
        if model.isSearching {
            switch model.searchPhase {
            case .running:
                bannerText(PlacesCopy.searching, id: "places.searching")
            case .failed(let message):
                bannerText("\(PlacesCopy.searchFailureTitle)：\(message)", id: "places.searchFailure")
            case .idle:
                if !hasClusters { bannerText(PlacesCopy.noSearchResult, id: "places.noResult") }
            }
        }
    }

    private func bannerText(_ text: String, id: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.control))
            .frame(maxWidth: .infinity)
            .transition(.opacity.combined(with: .scale(scale: 0.95)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
    }

    /// open 推入一个列表页。推之前先让输入框交出焦点：焦点还留着的话，返回时 SwiftUI 会把它还给输入框，键盘又自己弹出来。
    private func open(_ route: PlacesRoute) {
        searchFocused = false
        destination = route
    }

    /// backButton 是地图页左上角自己画的返回键：与详情页的返回键同一种圆形玻璃钮。
    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.title3.weight(.semibold))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.floating)
        .accessibilityLabel(PlacesCopy.back)
        .accessibilityIdentifier("places.back")
    }

    /// locateButton 在搜索按钮的正上方：圆形玻璃钮，与它同一列、同一个大小。
    private var locateButton: some View {
        Button(action: locate) {
            Image(systemName: model.location != nil ? "location.fill" : "location")
                .font(.title3)
                .symbolEffect(.pulse, isActive: model.isLocating)
        }
        .buttonStyle(.floating)
        .accessibilityLabel(PlacesCopy.locate)
        .accessibilityIdentifier("places.locate")
    }

    private func map(_ clusters: [PlaceCluster]) -> some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            ForEach(clusters) { cluster in
                if let cover = model.coverItem(of: cluster) {
                    let group = model.group(for: cluster)
                    Annotation(
                        "",
                        coordinate: CLLocationCoordinate2D(latitude: cluster.latitude, longitude: cluster.longitude),
                        anchor: .bottom
                    ) {
                        Button {
                            open(.group(group))
                        } label: {
                            PlaceBubble(cover: cover, count: cluster.count)
                        }
                        .buttonStyle(BubbleButtonStyle())
                        .accessibilityLabel(PlacesCopy.bubbleLabel(title: group.title, count: cluster.count))
                        .accessibilityIdentifier("places.bubble.\(cluster.id)")
                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    }
                    .annotationTitles(.hidden)
                }
            }
            if let location = model.mapLocation {
                Annotation(
                    "",
                    coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
                ) {
                    LocationDot()
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .onMapCameraChange(frequency: .onEnd) { context in
            currentRegion = context.region
            let rect = context.rect
            let world = MKMapSize.world
            let next = MapViewport(
                minX: rect.origin.x / world.width, minY: rect.origin.y / world.height,
                width: rect.size.width / world.width,
                height: rect.size.height / world.height, viewWidth: viewport.viewWidth)
            withAnimation(reduceMotion ? nil : Motion.snappy) { viewport = next }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            viewport.viewWidth = Double($0)
        }
        .overlay(alignment: .top) {
            PlacesTopBlur()
                .frame(height: PlacesTopBlur.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
        .accessibilityIdentifier("places.map")
    }

    /// frameAllIfNeeded 第一次进来时把镜头直接摆到框住全部照片的位置（不带动画）：照片可能在任何城市，不能指望默认的镜头恰好对着它们。
    private func frameAllIfNeeded() {
        guard !framedAll, let framing = model.framing(visibleTop: Self.visibleTop, visibleBottom: Self.visibleBottom)
        else { return }
        framedAll = true
        position = .region(Self.region(of: framing))
    }

    /// locate 取一次位置，平滑地把镜头移过去，地图上亮起蓝点；取不到时由 `PlacesModel.locate` 弹提示。
    /// 镜头与蓝点用的是地图坐标，不是定位给的 WGS-84（见 `MapDatum`）。
    private func locate() {
        Task {
            guard await model.locate(with: locator) != nil, let coordinate = model.mapLocation else { return }
            fly(
                to: MapFraming.Region(
                    latitude: coordinate.latitude, longitude: coordinate.longitude, latitudeSpan: 0.012,
                    longitudeSpan: 0.012))
        }
    }

    /// flyToMatches 把镜头摆到框住全部命中地点的位置，只用屏幕上没被遮挡的那一段：
    /// 上面让出顶部按钮栏与气泡自己的高度（气泡立在坐标之上），下面让出搜索栏，键盘开着时让出键盘。
    private func flyToMatches() {
        let bottom = keyboardUp ? Self.visibleBottomWithKeyboard : Self.visibleBottom
        guard let framing = model.framing(visibleTop: Self.visibleTop, visibleBottom: bottom) else { return }
        if regionBeforeSearch == nil { regionBeforeSearch = currentRegion }
        fly(to: framing)
    }

    /// visibleTop：顶部按钮栏约占屏幕的 12%，气泡（约 90 点高）立在坐标之上，坐标至少要落在 25% 以下，气泡顶才不会钻进按钮栏。
    private static let visibleTop = 0.25
    private static let visibleBottom = 0.88
    /// visibleBottomWithKeyboard：键盘约占下面三分之一多，再加上它上面的搜索栏。
    private static let visibleBottomWithKeyboard = 0.52

    private static func region(of framing: MapFraming.Region) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: framing.latitude, longitude: framing.longitude),
            span: MKCoordinateSpan(latitudeDelta: framing.latitudeSpan, longitudeDelta: framing.longitudeSpan))
    }

    private func fly(to region: MapFraming.Region) {
        animate(to: Self.region(of: region))
    }

    private func animate(to target: MKCoordinateRegion) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 1.0)) { position = .region(target) }
    }
}

/// PlacesMapDefaults 是读到影像库之前的镜头：深圳中西部。读到之后第一次进地图页就换成框住全部照片的镜头（`frameAllIfNeeded`），
/// 所以这里的值只在照片还没读到的那一瞬间用得上。
enum PlacesMapDefaults {
    static let initialRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.62, longitude: 114.08),
        span: MKCoordinateSpan(latitudeDelta: 0.90, longitudeDelta: 0.45))

    /// initialViewport 是首个相机事件到来之前用来聚合的视野，宽度先按常见的 402 点算，布局后会换成真实宽度。
    static let initialViewport = MapViewport.region(
        latitude: 22.62, longitude: 114.08, latitudeSpan: 0.90, longitudeSpan: 0.45, viewWidth: 402)
}
