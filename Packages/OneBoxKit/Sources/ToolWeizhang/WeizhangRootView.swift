import OneBoxCore
import OneBoxDesign
import SwiftUI

/// WeizhangRootView 是「违章举报」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct WeizhangRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                WeizhangPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.weizhang.root")
    }
}

/// WeizhangPage 是整页：导航栏右侧是「选择视频」（没有视频时）与收着「打点记录」「举报人资料」的菜单；
/// 页面里自上而下是没填完的提醒、新建举报、四个标签与当前标签的内容。
/// 打点记录、举报人资料、常用地址与常用备注都从这里以弹层呈现。
private struct WeizhangPage: View {
    let context: ToolContext
    @State private var model: WeizhangPageModel
    @State private var intake: VideoIntakeModel
    @State private var editor: ReportEditorModel
    @State private var map: MapPickerModel
    @State private var profile: ProfileModel?
    @State private var presetsOpen = false
    @State private var remarksOpen = false
    @State private var marksOpen = false
    @State private var editModel: ReportEditModel?
    @State private var editMap: MapPickerModel?
    /// showsPhotoPicker 与 showsFileImporter 是「选择视频」菜单打开两个系统选择器的开关（选择器挂在页面上，见 `videoImporter`）。
    @State private var showsPhotoPicker = false
    @State private var showsFileImporter = false
    /// marksAPI 是「打点记录」弹层用的接口：弹层每次打开都新建自己的状态，所以这里只留接口。
    private let marksAPI: any WeizhangMarksAPI

    init(context: ToolContext) {
        self.context = context
        let api = LiveWeizhangAPI(client: context.api)
        marksAPI = api
        let pageModel = WeizhangPageModel(
            metaAPI: api, presetsAPI: api, profileAPI: api, reportsAPI: api, recordsAPI: api, toasts: context.toasts)
        _model = State(initialValue: pageModel)
        // 视频大小的上限在启动信息里：按钮只在信息读到之后才出现，所以选视频时总是取得到。
        let intakeModel = VideoIntakeModel(
            uploadAPI: api, recognizeAPI: api, toasts: context.toasts,
            maxVideoBytes: { [weak pageModel] in pageModel?.meta?.maxVideoBytes })
        _intake = State(initialValue: intakeModel)
        let editorModel = ReportEditorModel(
            intake: intakeModel, geoAPI: api, plateAPI: api, writeAPI: api, toasts: context.toasts,
            meta: { [weak pageModel] in pageModel?.meta })
        // 保存好的举报在「待提交」里：页面切回去，让它就在眼前。
        editorModel.onSaved = { [weak pageModel] report in
            Task { await pageModel?.reportSaved(report) }
        }
        _editor = State(initialValue: editorModel)
        // 地图图片要带凭据取，不能交给 `AsyncImage`；同一张图只取一次，缓存随登录一起丢。
        let mapModel = MapPickerModel { request in
            await context.images.image(at: WeizhangGeo.mapPath, query: request.query, using: context.api)
        }
        mapModel.onPick = { [weak editorModel] point in
            guard let editorModel else { return }
            Task { await editorModel.pick(point) }
        }
        _map = State(initialValue: mapModel)
    }

    var body: some View {
        PageScaffold {
            content
        }
        .toolbar { toolbar }
        .videoImporter(model: intake, showsPhotos: $showsPhotoPicker, showsFiles: $showsFileImporter)
        .refreshable { await model.refresh() }
        .sheet(item: $profile) { ProfileSheet(model: $0).sheetDetents() }
        .sheet(isPresented: $presetsOpen) {
            PresetsSheet(model: model.presets) { editor.form.illegalAddr = $0 }
                .sheetDetents()
        }
        .sheet(isPresented: $remarksOpen) {
            RemarkSheet { editor.form.description = $0 }
                .sheetDetents()
        }
        .sheet(isPresented: $marksOpen) { MarksSheet(api: marksAPI).sheetDetents() }
        // 详情与编辑表单共用这一个弹层：点「编辑」时内容原地换成表单。先收起详情、再从它的 `onDismiss` 里弹第二个弹层，
        // 在 iOS 26 上弹不出来（界面测试里详情收起了，表单始终没出现）。
        // 详情跟着列表走：打开着的那条换了状态，详情也跟着变；它不在列表里了（提交成功被清掉、换了标签），详情随之收起。
        .sheet(
            isPresented: Binding(
                get: { model.detail != nil || editModel != nil },
                set: { if !$0 { closeSheet() } })
        ) {
            sheetContent
        }
        // 启动信息与列表的第一次读取由 `.task` 做（读完才开始轮询）；被别的标签盖住或 App 进了后台就歇着，回来补读一次。
        // 整个页面被换掉时视图模型随之释放，轮询跟着停。
        .task { await model.load() }
        // 切回「待提交」，记录列表在途的请求就不再需要了。
        .onChange(of: model.tab) { model.tabChanged() }
        .onToolRunning(
            start: {},
            pause: { model.pause() },
            resume: {
                model.resume()
                intake.foregrounded()
            }
        )
        // 选了视频就有上传与识别的进展要丢：离开这个应用之前，外壳会先问一声（对应 Web 的 `beforeunload`）。
        .onChange(of: intake.hasVideo) { _, has in
            context.leaveGuard.isDirty = has
        }
        // 地图跟着举报的位置走。这两条放在整页上而不是地图卡片上：视频被放弃时卡片先消失，位置清空的消息就没人收了，
        // 下一个视频的地图还停在上一个的位置。
        .onChange(of: editor.place?.gcj02) { _, point in map.pointChanged(to: point) }
        .onChange(of: editor.locating) { _, busy in map.busyChanged(to: busy) }
    }

    @ViewBuilder
    private var sheetContent: some View {
        if let editModel, let editMap, let meta = model.meta {
            EditReportSheet(editor: editModel, meta: meta, map: editMap, presets: model.presets)
        } else if let detail = model.detail {
            ReportDetailView(detail: detail, context: context) { startEditing(detail.report) }
                .sheetDetents()
        }
    }

    /// startEditing 把弹层里的详情换成这条举报的编辑表单。
    private func startEditing(_ report: WeizhangReport) {
        guard ReportEditNavigation.canEdit(report) else { return }
        let api = LiveWeizhangAPI(client: context.api)
        let editor = ReportEditModel(
            report: report, geoAPI: api, reportsAPI: api, toasts: context.toasts)
        editor.onSaved = { [weak model] updated in
            model?.reports.applyUpdate(updated)
        }
        let mapModel = MapPickerModel { request in
            await context.images.image(at: WeizhangGeo.mapPath, query: request.query, using: context.api)
        }
        mapModel.onPick = { point in
            Task { await editor.pick(point) }
        }
        editMap = mapModel
        editModel = editor
        model.closeDetail()
    }

    /// closeSheet 在弹层收起时（下拉、点关闭、保存或取消编辑）把详情与编辑的状态一并清掉。
    private func closeSheet() {
        model.closeDetail()
        editModel = nil
        editMap = nil
    }

    /// showsPickButton 与 Web 一致：选了视频之后入口就消失，换视频要先放弃当前这一个。
    private var showsPickButton: Bool {
        model.state.value != nil && !intake.hasVideo
    }

    // MARK: 导航栏

    /// toolbar 在页面读到之后才有：选择视频要启动信息里的大小上限，菜单里的两项也都依赖读到的资料。
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if showsPickButton {
                VideoPickerMenu(model: intake, showsPhotos: $showsPhotoPicker, showsFiles: $showsFileImporter)
            }
            if model.state.value != nil {
                PageMenu(WeizhangMessages.moreActions) {
                    Button {
                        marksOpen = true
                    } label: {
                        Label(WeizhangMessages.marksTitle, systemImage: "clock")
                    }
                    .accessibilityIdentifier("weizhang.marksButton")
                    Button {
                        profile = model.makeProfileModel()
                    } label: {
                        Label(WeizhangMessages.profileButton, systemImage: "person.text.rectangle")
                    }
                    .accessibilityIdentifier("weizhang.profileButton")
                }
                .accessibilityIdentifier("weizhang.menu")
            }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            skeleton
        case .failed(let message):
            InlineAlert(title: WeizhangMessages.loadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded:
            loaded
        }
    }

    /// skeleton 是启动信息读到之前的骨架：新建举报一块、列表一块；读屏只读第一块（「正在加载…」），第二块是装饰。
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            GroupedSection {
                LoadingPlaceholder(rows: 2)
                    .padding(Spacing.lg)
            }
            GroupedSection {
                LoadingPlaceholder(rows: 4)
                    .padding(Spacing.lg)
            }
            .accessibilityHidden(true)
        }
    }

    private var loaded: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if model.missing > 0 { missingBanner }
            newReport
            VStack(alignment: .leading, spacing: Spacing.md) {
                WeizhangTabStrip(model: model)
                tabContent
            }
        }
    }

    private var missingBanner: some View {
        GroupedSection {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(WeizhangMessages.profileMissingTitle)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.warning)
                    .accessibilityAddTraits(.isHeader)
                Text(WeizhangMessages.profileMissingDetail(model.missing))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            GroupedButtonRow(WeizhangMessages.fillProfile, systemImage: "person.text.rectangle") {
                profile = model.makeProfileModel()
            }
            .accessibilityIdentifier("weizhang.missing.fill")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.missing")
    }

    // MARK: 新建举报

    @ViewBuilder private var newReport: some View {
        if let meta = model.meta {
            NewReportView(
                editor: editor, map: map, meta: meta, toasts: context.toasts,
                onManageAddresses: { presetsOpen = true }, onPickRemark: { remarksOpen = true })
        }
    }

    // MARK: 标签内容

    @ViewBuilder
    private var tabContent: some View {
        switch model.tab {
        case .local:
            localList
        case .pending, .success, .failed:
            RecordListView(model: model.records) { profile = model.makeProfileModel() }
                // 换标签、资料补全都从第一页重新开始；离开这几个标签时任务随视图一起取消。
                .task(id: model.recordsKey) {
                    await model.records.restart(status: model.tab.rawValue, ready: model.recordsReady)
                }
        }
    }

    @ViewBuilder
    private var localList: some View {
        switch model.reports.phase {
        case .loading:
            GroupedSection {
                LoadingPlaceholder(rows: 3)
                    .padding(Spacing.lg)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("weizhang.reports.loading")
        case .failed(let message):
            InlineAlert(title: WeizhangMessages.reportsFailureTitle, message: message) {
                Task { await model.reports.retry() }
            }
        case .ready:
            if model.reports.reports.isEmpty {
                EmptyState(systemImage: "tray", title: WeizhangMessages.reportsEmpty)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("weizhang.reports.empty")
            } else {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(model.reports.reports) { ReportRowView(report: $0, model: model.reports) }
                }
                .accessibilityIdentifier("weizhang.reports.list")
            }
        }
    }
}

/// EditReportSheet 是编辑弹层的内容。「常用地址」与「常用备注」两个选择弹层挂在它自己身上，
/// 选中的内容写进正在编辑的表单；页面上同名的两个弹层写的是新建举报的表单。
private struct EditReportSheet: View {
    let editor: ReportEditModel
    let meta: WeizhangMeta
    let map: MapPickerModel
    let presets: PresetsModel

    @State private var presetsOpen = false
    @State private var remarksOpen = false

    var body: some View {
        ReportEditView(
            model: editor, meta: meta, map: map,
            onManageAddresses: { presetsOpen = true },
            onPickRemark: { remarksOpen = true }
        )
        .sheet(isPresented: $presetsOpen) {
            PresetsSheet(model: presets) { editor.form.illegalAddr = $0 }
                .sheetDetents()
        }
        .sheet(isPresented: $remarksOpen) {
            RemarkSheet { editor.form.description = $0 }
                .sheetDetents()
        }
        .sheetDetents()
    }
}
