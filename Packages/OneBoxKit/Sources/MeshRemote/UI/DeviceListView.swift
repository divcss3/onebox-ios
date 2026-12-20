import SwiftUI

struct DeviceListView: View {
    let connection: MeshServerConnection

    @Environment(AppState.self) private var app
    @State private var searchText = ""
    @State private var showOfflineDevices = true
    @State private var showAbout = false
    @State private var prefs: DeviceListPreferences

    init(connection: MeshServerConnection) {
        self.connection = connection
        _prefs = State(initialValue: DeviceListPreferences(profileId: connection.profile.id))
    }

    var body: some View {
        Group {
            if connection.meshes.isEmpty && connection.nodes.isEmpty {
                ProgressView("正在加载设备…")
            } else {
                deviceList
            }
        }
            .navigationTitle("设备")
            .toolbar { toolbarContent }
            .searchable(text: $searchText, prompt: "搜索设备")
            .refreshable { await connection.refreshDeviceList() }
            .navigationDestination(for: MeshNode.self) { node in
                DeviceDetailView(connection: connection, nodeId: node.id)
            }
            .overlay(alignment: .bottom) {
                switch connection.state {
                case .reconnecting, .connecting:
                    ReconnectingBanner()
                case .failed(let message):
                    DisconnectedBanner(message: message,
                                       onRetry: { Task { await connection.reconnect() } },
                                       onSignOut: { app.signOut() })
                default:
                    EmptyView()
                }
            }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
    }

    private var filteredNodes: [MeshNode] {
        var nodes = Array(connection.nodes.values)
        if !showOfflineDevices {
            nodes = nodes.filter { $0.isOnline || connection.isLocalDevice($0) }
        }
        if !searchText.isEmpty {
            nodes = nodes.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.host ?? "").localizedCaseInsensitiveContains(searchText)
                || ($0.ip ?? "").localizedCaseInsensitiveContains(searchText)
            }
        }
        return nodes
    }

    private var deviceList: some View {
        let nodes = filteredNodes
        let searching = !searchText.isEmpty

        // Favourites are hoisted into their own pinned section and removed from
        // their group, so a device never appears twice in the list.
        let favorites = nodes.filter { prefs.isFavorite($0.id) }
        let favoriteIds = Set(favorites.map(\.id))
        let rest = nodes.filter { !favoriteIds.contains($0.id) }

        let grouped = Dictionary(grouping: rest, by: \.meshId)
        let knownMeshIds = Set(connection.meshes.map(\.id))
        // Devices shared directly with the user (not via a device-group membership)
        // arrive under a mesh the user has no group rights to, so that mesh never
        // appears in `connection.meshes`. Collect them into their own section so
        // they aren't dropped from the list even though the summary counts them.
        let ungroupedNodes = rest.filter { !knownMeshIds.contains($0.meshId) }

        return List {
            summaryHeader

            if !favorites.isEmpty {
                groupSection(id: "favorites", title: "收藏",
                             icon: "star.fill", nodes: favorites, searching: searching)
            }

            ForEach(connection.meshes) { mesh in
                if let meshNodes = grouped[mesh.id], !meshNodes.isEmpty {
                    groupSection(id: mesh.id, title: mesh.name,
                                 nodes: meshNodes, searching: searching)
                }
            }

            if !ungroupedNodes.isEmpty {
                groupSection(id: "other", title: "其他设备",
                             nodes: ungroupedNodes, searching: searching)
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if nodes.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
    }

    /// A section whose header collapses the group. Collapsing is ignored while
    /// searching — a match must never stay hidden behind a collapsed header.
    @ViewBuilder
    private func groupSection(id: String, title: String, icon: String? = nil,
                              nodes: [MeshNode], searching: Bool) -> some View {
        let collapsed = !searching && prefs.isCollapsed(id)
        Section {
            if !collapsed { deviceRows(nodes) }
        } header: {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { prefs.toggleCollapsed(id) }
            } label: {
                HStack(spacing: 6) {
                    if let icon {
                        Image(systemName: icon)
                            .foregroundStyle(.yellow)
                    }
                    Text(title)
                    Text("\(nodes.count)")
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(collapsed ? -90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(searching)
        }
    }

    @ViewBuilder
    private func deviceRows(_ nodes: [MeshNode]) -> some View {
        ForEach(nodes.sorted {
            if $0.isOnline != $1.isOnline { return $0.isOnline }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }) { node in
            NavigationLink(value: node) {
                DeviceRow(node: node, isLocal: connection.isLocalDevice(node))
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                favoriteButton(node)
            }
            .contextMenu {
                favoriteButton(node)
            }
        }
    }

    private func favoriteButton(_ node: MeshNode) -> some View {
        let isFavorite = prefs.isFavorite(node.id)
        return Button {
            withAnimation { prefs.toggleFavorite(node.id) }
        } label: {
            Label(isFavorite ? "取消收藏" : "添加到收藏",
                  systemImage: isFavorite ? "star.slash" : "star")
        }
        .tint(.yellow)
    }

    private var summaryHeader: some View {
        let all = Array(connection.nodes.values)
        let online = all.filter(\.isOnline).count
        let relay = all.filter { !$0.isOnline && connection.isLocalDevice($0) }.count
        return Section {
            HStack(spacing: 16) {
                StatBadge(count: online, label: "在线", color: .green)
                if relay > 0 {
                    StatBadge(count: relay, label: "中继", color: .teal)
                }
                StatBadge(count: all.count - online - relay, label: "离线", color: .secondary)
                Spacer()
                Text(connection.profile.displayName.isEmpty
                     ? connection.profile.host
                     : connection.profile.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.vertical, 2)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle("显示离线设备", isOn: $showOfflineDevices)
                if !prefs.collapsedGroups.isEmpty {
                    Button("展开所有分组", systemImage: "chevron.down") {
                        withAnimation { prefs.expandAll() }
                    }
                }
                Divider()
                Button("关于 MeshRemote", systemImage: "info.circle") {
                    showAbout = true
                }
                Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    app.signOut()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }
}

struct StatBadge: View {
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text("\(count) \(label)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}

struct DeviceRow: View {
    let node: MeshNode
    var isLocal: Bool = false

    private var reachable: Bool { node.isOnline || isLocal }
    private var dotColor: Color {
        node.isOnline ? .green : (isLocal ? .teal : Color(.systemGray4))
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                DeviceGlyph(node: node, isLocal: isLocal, reachable: reachable, size: 28)
                    .frame(width: 40, height: 40)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 9))
                Circle()
                    .fill(dotColor)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                    .offset(x: 3, y: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(node.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if isLocal, !node.isOnline {
                        Text(node.host.flatMap { "\($0) · 经中继" } ?? "经中继")
                    } else if let os = node.osDescription, !os.isEmpty {
                        Text(os)
                    } else if let host = node.host {
                        Text(host)
                    } else {
                        Text(node.isOnline ? "在线" : "离线")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer()

            if !node.users.isEmpty {
                Image(systemName: "person.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .opacity(reachable ? 1 : 0.55)
    }
}

/// Shared chrome for the banners that sit at the bottom of the device list, so
/// the two can't drift apart in corner radius, inset or transition.
private extension View {
    func bottomBanner() -> some View {
        self
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Shown while the control socket is being re-established after the app
/// returns from the background. Non-blocking on purpose — the device list
/// stays usable and the session resumes underneath it.
struct ReconnectingBanner: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("正在重新连接…")
                .font(.footnote)
            Spacer()
        }
        .bottomBanner()
    }
}

struct DisconnectedBanner: View {
    let message: String
    let onRetry: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
            Text(message)
                .font(.footnote)
                .lineLimit(2)
            Spacer()
            Button("重试", action: onRetry)
                .font(.footnote.weight(.semibold))
            Button("退出登录", action: onSignOut)
                .font(.footnote.weight(.semibold))
        }
        .bottomBanner()
    }
}
