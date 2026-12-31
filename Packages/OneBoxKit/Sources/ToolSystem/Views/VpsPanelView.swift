import OneBoxCore
import OneBoxDesign
import SwiftUI

/// VpsPanelView 是「系统管理 → VPS 线路」里的线路管理面板，排在域名表单之前，对齐 Web 的 `VpsPanel.vue`。
/// 外网入口（frp）与币安出口各自选一条线路，切换前服务器会先探测目标线路。
struct VpsPanelView: View {
    @State private var model: VpsViewModel

    init(context: ToolContext) {
        _model = State(initialValue: VpsViewModel(context: context))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            Text(SystemMessages.vpsIntro)
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("system.vps.intro")
            switch model.state {
            case .loading:
                OneBoxCard { LoadingPlaceholder(rows: 3) }
            case .failed(let message):
                InlineAlert(title: SystemMessages.vpsLoadFailure, message: message) {
                    Task { await model.load() }
                }
            case .loaded(let payload):
                VpsLoadedView(model: model, payload: payload)
            }
        }
        .task { await model.loadIfNeeded() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.vps.panel")
    }
}

private struct VpsOption: Identifiable, Equatable {
    let id: Int
    let label: String
}

/// VpsLoadedView 是读到线路之后的全部内容：两张切换卡、线路表单与线路列表。
private struct VpsLoadedView: View {
    @Bindable var model: VpsViewModel
    let payload: VpsPayload

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            routeCards
            nodeList
        }
    }

    private var options: [VpsOption] {
        model.nodes.map { VpsOption(id: $0.id, label: $0.name) }
    }

    private var routeCards: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            VpsRouteCard(
                title: SystemMessages.vpsIngressTitle,
                note: SystemMessages.vpsIngressNote(payload.domain),
                current: model.ingressCurrent,
                options: options,
                choice: $model.ingressChoice,
                pickLabel: SystemMessages.vpsIngressPick,
                buttonTitle: SystemMessages.vpsSwitchIngress,
                isLoading: model.switching == .ingress,
                disabled: model.switching != nil,
                failure: model.ingressFailure,
                identifier: "system.vps.ingress"
            ) {
                Task { await model.switchIngress() }
            }
            VpsRouteCard(
                title: SystemMessages.vpsEgressTitle,
                note: SystemMessages.vpsEgressNote,
                current: model.egressCurrent,
                options: options,
                choice: $model.egressChoice,
                pickLabel: SystemMessages.vpsEgressPick,
                buttonTitle: SystemMessages.vpsSwitchEgress,
                isLoading: model.switching == .egress,
                disabled: model.switching != nil,
                failure: model.egressFailure,
                identifier: "system.vps.egress"
            ) {
                Task { await model.switchEgress() }
            }
        }
    }

    private var nodeList: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(SystemMessages.vpsNodeList)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.sm)
                OneBoxButton(
                    SystemMessages.vpsAddNode, variant: .secondary, size: .small,
                    action: { model.beginAdd() }
                )
                .disabled(model.saving)
                .accessibilityIdentifier("system.vps.add")
            }
            if model.formOpen {
                nodeForm
            }
            if !model.listFailure.isEmpty {
                Text(model.listFailure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("system.vps.listFailure")
            }
            if payload.nodes.isEmpty, !model.formOpen {
                EmptyHint(SystemMessages.vpsNoNodes)
                    .accessibilityIdentifier("system.vps.empty")
            }
            ForEach(payload.nodes) { node in
                nodeCard(node)
            }
        }
    }

    private var nodeForm: some View {
        SystemFormCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(model.editingID == nil ? SystemMessages.vpsAddNode : SystemMessages.vpsEditNode)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                OneBoxTextField(
                    SystemMessages.vpsName, text: $model.name,
                    placeholder: "例如 韩国", identifier: "system.vps.name"
                )
                .disabled(model.saving)
                OneBoxTextField(
                    SystemMessages.vpsIP, text: $model.ip,
                    placeholder: "43.155.211.71", keyboard: .decimalPad, identifier: "system.vps.ip"
                )
                .disabled(model.saving)
                OneBoxTextField(
                    SystemMessages.vpsProxy, text: $model.proxyURL,
                    placeholder: "socks5://127.0.0.1:1081", keyboard: .URL, identifier: "system.vps.proxy"
                )
                .disabled(model.saving)
                Text(SystemMessages.vpsProxyNote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                if !model.formFailure.isEmpty {
                    Text(model.formFailure)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("system.vps.formFailure")
                }
                HStack(spacing: Spacing.sm) {
                    OneBoxButton(
                        SystemMessages.vpsSave, isLoading: model.saving,
                        action: { Task { await model.saveNode() } }
                    )
                    .disabled(model.saving)
                    .accessibilityIdentifier("system.vps.save")
                    OneBoxButton(
                        SystemMessages.vpsCancel, variant: .secondary,
                        action: { model.cancelForm() }
                    )
                    .disabled(model.saving)
                    .accessibilityIdentifier("system.vps.cancel")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.vps.form")
    }

    private func nodeCard(_ node: VpsNode) -> some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(node.name)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                    if model.isIngress(node) {
                        Text(SystemMessages.vpsBadgeIngress)
                            .font(Typography.note)
                            .foregroundStyle(.link)
                    }
                    if model.isEgress(node) {
                        Text(SystemMessages.vpsBadgeEgress)
                            .font(Typography.note)
                            .foregroundStyle(.link)
                    }
                    Spacer(minLength: 0)
                }
                Text("IP：\(node.ip)")
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                Text("\(SystemMessages.vpsProxy)：\(node.proxyURL)")
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                HStack(spacing: Spacing.sm) {
                    OneBoxButton(
                        SystemMessages.vpsEdit, variant: .secondary, size: .small,
                        action: { model.beginEdit(node) }
                    )
                    .disabled(model.saving || model.deletingID != nil)
                    .accessibilityIdentifier("system.vps.edit.\(node.id)")
                    OneBoxButton(
                        model.confirmingDeleteID == node.id
                            ? SystemMessages.vpsConfirmDelete : SystemMessages.vpsDelete,
                        variant: model.confirmingDeleteID == node.id ? .danger : .plain,
                        size: .small, isLoading: model.deletingID == node.id,
                        action: { Task { await model.askOrDelete(node) } }
                    )
                    .accessibilityLabel(
                        "\(model.confirmingDeleteID == node.id ? SystemMessages.vpsConfirmDelete : SystemMessages.vpsDelete)\(node.name)"
                    )
                    .accessibilityIdentifier("system.vps.delete.\(node.id)")
                    if model.confirmingDeleteID == node.id {
                        OneBoxButton(
                            SystemMessages.vpsCancel, variant: .secondary, size: .small,
                            action: { model.cancelDelete() }
                        )
                        .disabled(model.deletingID != nil)
                        .accessibilityIdentifier("system.vps.deleteCancel.\(node.id)")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.vps.node.\(node.id)")
    }
}

/// VpsRouteCard 是外网入口或币安出口中的一张：当前选择、下拉选线路、切换按钮与失败提示。
private struct VpsRouteCard: View {
    let title: String
    let note: String
    let current: String
    let options: [VpsOption]
    @Binding var choice: Int?
    let pickLabel: String
    let buttonTitle: String
    let isLoading: Bool
    let disabled: Bool
    let failure: String
    let identifier: String
    let action: @MainActor () -> Void

    var body: some View {
        GroupedSection(title, footer: note) {
            GroupedRow(SystemMessages.vpsCurrent, value: current)
            HStack(spacing: Spacing.md) {
                Text(pickLabel)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                Spacer(minLength: Spacing.sm)
                Picker(pickLabel, selection: $choice) {
                    ForEach(options) { option in
                        Text(option.label).tag(Optional(option.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(Token.link)
                .disabled(disabled || options.isEmpty)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: Metrics.minTapTarget)
            GroupedButtonRow(buttonTitle, isLoading: isLoading, action: action)
                .disabled(disabled || options.isEmpty || choice == nil)
                .accessibilityIdentifier("\(identifier).switch")
            if !failure.isEmpty {
                Text(failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("\(identifier).failure")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}
