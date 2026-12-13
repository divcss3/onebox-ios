import OneBoxCore
import OneBoxDesign
import SwiftUI

/// MoreView 是「更多」标签的根：标签栏里放不下的应用（点一个推入它）、账号（邮箱与退出登录）与页脚（版本与 IPv6）。
/// 一个应用也没有授权的成员只看得到这一页，所以它也承担「还没有应用」的说明。
struct MoreView: View {
    /// emptyMessage 是 Web 首页对没有任何授权的成员说的话，逐字一致。
    static let emptyMessage = "还没有给你开通任何应用，请联系管理员。"

    let model: ShellModel
    let footer: ServerFooterModel
    let appVersion: String
    let api: APIClient
    let toasts: ToastCenter

    @Environment(\.openURL) private var openURL
    @State private var showsLogoutConfirm = false
    @State private var isFetchingUpdateLink = false

    private var appUpdateService: AppUpdateService { AppUpdateService(api: api) }

    var body: some View {
        PageScaffold {
            if model.tabTools.isEmpty && model.moreTools.isEmpty {
                EmptyState(systemImage: "square.grid.2x2", title: "OneBox", message: Self.emptyMessage)
            }
            if !model.moreTools.isEmpty {
                GroupedSection("应用") {
                    ForEach(model.moreTools, id: \.meta.id) { tool in
                        Button {
                            model.openMoreTool(tool.meta.id)
                        } label: {
                            MoreToolRow(toolID: tool.meta.id, title: tool.meta.title)
                        }
                        .buttonStyle(.groupedRow)
                        .accessibilityIdentifier("more.tool.\(tool.meta.id)")
                    }
                }
            }
            GroupedSection("账号") {
                GroupedRow(
                    "邮箱", value: model.identity.email, systemImage: "person.crop.circle", valueFitsOnOneLine: true
                )
                .accessibilityIdentifier("more.account")
                if model.identity.isSuper {
                    GroupedButtonRow(ShellMessages.updateApp, systemImage: "arrow.down.app") {
                        Task { await openAppUpdate() }
                    }
                    .disabled(isFetchingUpdateLink)
                    .accessibilityIdentifier("more.update")
                }
                if model.showsLogout {
                    GroupedButtonRow(
                        ShellMessages.logoutConfirm, systemImage: "rectangle.portrait.and.arrow.right", tone: .danger
                    ) {
                        showsLogoutConfirm = true
                    }
                    .disabled(model.isLoggingOut)
                    .accessibilityIdentifier("more.logout")
                }
            }
            ServerFooter(footer: footer, appVersion: appVersion)
        }
        .navigationTitle(ShellLayout.moreTitle)
        .toolbarTitleDisplayMode(.inline)
        // 用 alert 而不是 confirmationDialog：后者在新系统上是个指向别处的气泡，还会省掉「取消」按钮。
        .alert(ShellMessages.logoutTitle, isPresented: $showsLogoutConfirm) {
            Button(ShellMessages.logoutCancel, role: .cancel) {}
            Button(ShellMessages.logoutConfirm, role: .destructive) {
                Task { await model.requestLogout() }
            }
            .accessibilityIdentifier("more.logout.confirm")
        } message: {
            Text(ShellMessages.logoutMessage)
        }
        // 每次回到这一页问一次：服务器升级、换了网络之后，页脚要跟上。
        .task { await footer.load() }
    }

    @MainActor
    private func openAppUpdate() async {
        if isFetchingUpdateLink { return }
        isFetchingUpdateLink = true
        defer { isFetchingUpdateLink = false }
        do {
            let link = try await appUpdateService.installLink()
            guard let url = URL(string: link.url) else { return }
            openURL(url)
        } catch let error as ApiError {
            toasts.error(error.message)
        } catch is CancellationError {
            return
        } catch {
            toasts.error(Messages.networkFailure)
        }
    }
}

/// MoreToolRow 是应用列表里的一行：应用图标、名字与箭头。图标与 Web 共用同一份文件。
private struct MoreToolRow: View {
    let toolID: String
    let title: String

    @ScaledMetric(relativeTo: .title3) private var iconSize: CGFloat = 30

    var body: some View {
        HStack(spacing: Spacing.md) {
            AppIconView(toolID: toolID, size: iconSize)
            Text(title)
                .font(Typography.rowTitle)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.inkMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.minTapTarget)
        .accessibilityElement(children: .combine)
    }
}
