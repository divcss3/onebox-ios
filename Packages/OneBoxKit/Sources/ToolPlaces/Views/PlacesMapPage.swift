import MapKit
import OneBoxDesign
import SwiftUI
import UIKit

/// PlacesMapPage 是「地点」页的主画布：Apple 地图铺满全屏，上面是照片气泡。
/// 四枚悬浮按钮：右上角（导航栏里）是「我的收藏」，搜到东西时它左边多出「查看全部」，两枚合成一组；
/// 右下角自下而上是搜索与定位。左下角什么也不放（地图自带的「法律信息」是 MapKit 的版权标注，去不掉）。
struct PlacesMapPage: View {
    @Environment(PlacesModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var position = MapCameraPosition.region(PlacesMapDefaults.initialRegion)
    @State private var viewport = PlacesMapDefaults.initialViewport
    @State private var searchExpanded = false
    @State private var keyboardUp = false
    @FocusState private var searchFocused: Bool
    /// destination 是正在推入的页面；点气泡、「查看全部」与爱心都经 `open`，在这里统一先收键盘。
    @State private var destination: PlacesRoute?

    var body: some View {
        @Bindable var model = model
        let clusters = model.clusters(in: viewport)
        ZStack(alignment: .bottom) {
            map(clusters)
            VStack(alignment: .trailing, spacing: Spacing.md) {
                if model.isSearching && clusters.isEmpty {
                    Text(PlacesCopy.noSearchResult)
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, Spacing.lg)
                        .padding(.vertical, Spacing.sm)
                        .glassEffect(.regular, in: .capsule)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                        .accessibilityIdentifier("places.noResult")
                }
                locateButton
                PlacesSearchBar(
                    query: $model.query, expanded: $searchExpanded, focused: $searchFocused,
                    onSubmit: {
                        keyboardUp = false
                        flyToMatches()
                    })
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.sm)
            .animation(reduceMotion ? nil : Motion.snappy, value: clusters.isEmpty)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PlacesTopActions(results: model.resultsGroup, favorites: model.favoritesGroup, open: open)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        // 地图页不要标题：外壳按应用名放的标题在这里只会盖在地图上。
        .toolbar(removing: .title)
        // 边打字边筛：停一小会儿（等输入告一段落）再把镜头摆到框住命中地点的位置，免得地图上看起来什么也没有。
        .task(id: model.query) {
            guard model.isSearching else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            flyToMatches()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
        // 推入的页面挂在外壳的导航栈上、不在这一页的视图树里，这一页设的环境值传不过去，要再设一次。
        .navigationDestination(item: $destination) { route in
            switch route {
            case .group(let group): PlaceGridPage(group: group).environment(model)
            }
        }
    }

    /// open 推入一个列表页。推之前先让输入框交出焦点：焦点还留着的话，返回时 SwiftUI 会把它还给输入框，键盘又自己弹出来。
    private func open(_ route: PlacesRoute) {
        searchFocused = false
        destination = route
    }

    /// locateButton 在搜索按钮的正上方：圆形玻璃钮，与它同一列、同一个大小。
    private var locateButton: some View {
        Button(action: locate) {
            Image(systemName: model.showsLocation ? "location.fill" : "location").font(.title3)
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
            if model.showsLocation {
                Annotation(
                    "",
                    coordinate: CLLocationCoordinate2D(
                        latitude: PlacesLibrary.currentLocation.latitude,
                        longitude: PlacesLibrary.currentLocation.longitude)
                ) {
                    LocationDot()
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .onMapCameraChange(frequency: .onEnd) { context in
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
        .ignoresSafeArea()
        .accessibilityIdentifier("places.map")
    }

    /// locate 把镜头平滑地移到模拟的当前位置，并亮起蓝点。
    private func locate() {
        model.showsLocation = true
        fly(
            to: MapFraming.Region(
                latitude: PlacesLibrary.currentLocation.latitude, longitude: PlacesLibrary.currentLocation.longitude,
                latitudeSpan: 0.012, longitudeSpan: 0.012))
    }

    /// flyToMatches 把镜头摆到框住全部命中地点的位置，只用屏幕上没被遮挡的那一段：
    /// 上面让出导航栏与气泡自己的高度（气泡立在坐标之上），下面让出搜索栏，键盘开着时让出键盘。
    private func flyToMatches() {
        let bottom = keyboardUp ? Self.visibleBottomWithKeyboard : Self.visibleBottom
        guard let framing = model.framing(visibleTop: Self.visibleTop, visibleBottom: bottom) else { return }
        fly(to: framing)
    }

    /// visibleTop：导航栏约占屏幕的 13%，气泡（约 89 点高）立在坐标之上，坐标至少要落在 25% 以下，气泡顶才不会钻进导航栏。
    private static let visibleTop = 0.25
    private static let visibleBottom = 0.88
    /// visibleBottomWithKeyboard：键盘约占下面三分之一多，再加上它上面的搜索栏。
    private static let visibleBottomWithKeyboard = 0.52

    private func fly(to region: MapFraming.Region) {
        let target = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: region.latitude, longitude: region.longitude),
            span: MKCoordinateSpan(latitudeDelta: region.latitudeSpan, longitudeDelta: region.longitudeSpan))
        withAnimation(reduceMotion ? nil : .smooth(duration: 1.0)) { position = .region(target) }
    }
}

/// PlacesMapDefaults 是进入页面时的镜头：深圳中西部，光明区的三处合成一个气泡，缩小或放大就能看到聚合与展开。
/// 香港那一簇落在屏幕下方偏左，不会被右下角的定位与搜索按钮压住。
enum PlacesMapDefaults {
    static let initialRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.62, longitude: 114.08),
        span: MKCoordinateSpan(latitudeDelta: 0.90, longitudeDelta: 0.45))

    /// initialViewport 是首个相机事件到来之前用来聚合的视野，宽度先按常见的 402 点算，布局后会换成真实宽度。
    static let initialViewport = MapViewport.region(
        latitude: 22.62, longitude: 114.08, latitudeSpan: 0.90, longitudeSpan: 0.45, viewWidth: 402)
}
