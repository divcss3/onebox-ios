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

/// WeizhangPage 是整页：顶部的「打点记录」「举报人资料」入口与没填完的提醒、新建举报、四个标签与「待提交」的举报列表。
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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 悬浮的选择视频按钮出现时，给它留出位置，最后几行才能滚到它上面。
        .contentMargins(.bottom, showsPickButton ? 88 : 0, for: .scrollContent)
        .overlay(alignment: .bottomTrailing) {
            if showsPickButton {
                VideoPickerMenu(model: intake)
                    .padding(20)
            }
        }
        .refreshable { await model.refresh() }
        .sheet(item: $profile) { ProfileSheet(model: $0) }
        .sheet(isPresented: $presetsOpen) {
            PresetsSheet(model: model.presets) { editor.form.illegalAddr = $0 }
        }
        .sheet(isPresented: $remarksOpen) {
            RemarkSheet { editor.form.description = $0 }
        }
        .sheet(isPresented: $marksOpen) { MarksSheet(api: marksAPI) }
        // 详情跟着列表走：打开着的那条换了状态，详情也跟着变；它不在列表里了（提交成功被清掉、换了标签），详情随之收起。
        .sheet(
            isPresented: Binding(
                get: { model.detail != nil },
                set: { if !$0 { model.closeDetail() } })
        ) {
            if let detail = model.detail { ReportDetailView(detail: detail, context: context) }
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

    /// showsPickButton 与 Web 一致：选了视频之后按钮就消失，换视频要先放弃当前这一个。
    private var showsPickButton: Bool {
        model.state.value != nil && !intake.hasVideo
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            Text(LoadMessages.loading)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("loadState.loading")
        case .failed(let message):
            InlineAlert(title: WeizhangMessages.loadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if model.missing > 0 { missingBanner }
            newReport
            WeizhangTabStrip(model: model)
            tabContent
        }
    }

    // MARK: 顶部

    /// header 放两个按钮：字放得很大时并排放不下（标签会被挤成一字一行），改成上下排。
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                headerButtons
            }
            VStack(alignment: .leading, spacing: 8) { headerButtons }
        }
    }

    @ViewBuilder
    private var headerButtons: some View {
        OneBoxButton(WeizhangMessages.marksTitle, systemImage: "clock", variant: .secondary, size: .small) {
            marksOpen = true
        }
        .accessibilityIdentifier("weizhang.marksButton")
        OneBoxButton(
            WeizhangMessages.profileButton, systemImage: "person.text.rectangle", variant: .secondary, size: .small
        ) {
            profile = model.makeProfileModel()
        }
        .accessibilityIdentifier("weizhang.profileButton")
    }

    private var missingBanner: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(WeizhangMessages.profileMissingTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.warning)
                        .accessibilityAddTraits(.isHeader)
                    Text(WeizhangMessages.profileMissingDetail(model.missing))
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                }
                OneBoxButton(WeizhangMessages.fillProfile, variant: .secondary, size: .small) {
                    profile = model.makeProfileModel()
                }
                .accessibilityIdentifier("weizhang.missing.fill")
            }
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
            Text(LoadMessages.loading)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.reports.loading")
        case .failed(let message):
            InlineAlert(title: WeizhangMessages.reportsFailureTitle, message: message) {
                Task { await model.reports.retry() }
            }
        case .ready:
            if model.reports.reports.isEmpty {
                EmptyHint(WeizhangMessages.reportsEmpty)
                    .accessibilityIdentifier("weizhang.reports.empty")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(model.reports.reports) { ReportRowView(report: $0, model: model.reports) }
                }
                .accessibilityIdentifier("weizhang.reports.list")
            }
        }
    }
}
