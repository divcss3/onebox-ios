#if DEBUG
    import OneBoxCore
    import OneBoxDesign
    import SwiftUI

    /// DesignGallery 是设计系统的陈列页，只在 Debug 构建里有，用启动参数 `-OneBoxOpenTool __gallery` 打开：
    /// 把 Token、字体层级、圆角、按钮、输入框、分组列表、卡片与标签、读数据的几种状态、空状态、图标、远程图片、提示与玻璃各摆一份。
    /// 界面测试在浅色、深色与最大字号下各截一遍，用眼睛检查对比度、对齐、点击范围与玻璃的样子。
    struct DesignGallery: View {
        @State private var toasts: ToastCenter
        @State private var context: ToolContext
        @State private var address = "https://box.example.test"
        @State private var email = "me@example.test"
        @State private var code = ""
        @State private var amount = "12.5"
        @State private var json = "{\n  \"mode\": \"rule\"\n}"
        @State private var notify = true

        @Environment(\.dynamicTypeSize) private var typeSize

        init() {
            let toasts = ToastCenter(clock: GalleryNeverClock())
            _toasts = State(initialValue: toasts)
            _context = State(initialValue: .gallery(toasts: toasts))
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    Text("设计系统")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    colors
                    typography
                    radii
                    buttons
                    fields
                    grouped
                    cards
                    loadStates
                    emptyStates
                    imagery
                    toastSection
                    glass
                    Text("— 完 —")
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("gallery.end")
                }
                .padding(Spacing.lg)
                .padding(.bottom, 80)
            }
            .scrollIndicators(.hidden)
            .background(.canvas)
            .toastHost(toasts)
            .environment(\.toolContext, context)
        }

        // MARK: 颜色

        private var colors: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("颜色", subtitle: "名字与 Web 的 main.css 一一对应")
                LazyVGrid(
                    columns: [
                        GridItem(
                            .adaptive(minimum: typeSize.isAccessibilitySize ? 160 : 96), spacing: 12, alignment: .top)
                    ],
                    spacing: 12
                ) {
                    Swatch(name: "canvas", color: Token.canvas)
                    Swatch(name: "surface", color: Token.surface)
                    Swatch(name: "line", color: Token.line)
                    Swatch(name: "ink", color: Token.ink)
                    Swatch(name: "inkSoft", color: Token.inkSoft)
                    Swatch(name: "inkMuted", color: Token.inkMuted)
                    Swatch(name: "accent", color: Token.accent)
                    Swatch(name: "link", color: Token.link)
                    Swatch(name: "danger", color: Token.danger)
                    Swatch(name: "success", color: Token.success)
                    Swatch(name: "warning", color: Token.warning)
                    Swatch(name: "rise", color: Token.rise)
                    Swatch(name: "fall", color: Token.fall)
                    Swatch(name: "shade", color: Token.shade)
                    Swatch(name: "thumb", color: Token.thumb)
                    Swatch(name: "emaFast", color: Token.emaFast)
                    Swatch(name: "emaMid", color: Token.emaMid)
                    Swatch(name: "emaSlow", color: Token.emaSlow)
                }
            }
        }

        // MARK: 字体层级与圆角

        private var typography: some View {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SectionHeader("字体层级", subtitle: "只用系统文本样式，跟随动态字体；数字等宽")
                OneBoxCard {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("¥ 12,345.67").font(Typography.display).foregroundStyle(.ink)
                        Text("display · 汇总读数").font(Typography.note).foregroundStyle(.inkSoft)
                        Text("title · 弹层与空状态的标题").font(Typography.title).foregroundStyle(.ink)
                        Text("cardTitle · 卡片里的小标题").font(Typography.cardTitle).foregroundStyle(.ink)
                        Text("rowTitle · 列表行的主文字").font(Typography.rowTitle).foregroundStyle(.ink)
                        Text("rowDetail · 副标题与右侧的值").font(Typography.rowDetail).foregroundStyle(.inkSoft)
                        Text("+1,234.56").font(Typography.figure).foregroundStyle(.rise)
                        Text("note · 分组外的小标题与脚注").font(Typography.note).foregroundStyle(.inkSoft)
                        Text("caption · 标签与时间戳").font(Typography.caption).foregroundStyle(.inkSoft)
                    }
                }
            }
        }

        private var radii: some View {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SectionHeader("圆角", subtitle: "卡片与控件 16，缩略图 8，都是连续曲线")
                // 大字号下三块并排放不下名字，改成竖排。
                if typeSize.isAccessibilitySize {
                    VStack(spacing: Spacing.md) { radiusSamples }
                } else {
                    HStack(spacing: Spacing.md) { radiusSamples }
                }
            }
        }

        @ViewBuilder private var radiusSamples: some View {
            RadiusSample(name: "card 26", radius: Radius.card)
            RadiusSample(name: "control 16", radius: Radius.control)
            RadiusSample(name: "thumb 8", radius: Radius.thumb)
        }

        // MARK: 按钮

        private var buttons: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("按钮", subtitle: "系统玻璃样式；一个页面至多一个实心按钮，这里为了陈列才全摆出来")
                OneBoxButton("主要按钮", systemImage: "checkmark", fullWidth: true) {}
                OneBoxButton("次要按钮", variant: .secondary, fullWidth: true) {}
                ViewThatFits(in: .horizontal) {
                    GlassGroup(spacing: 12) {
                        HStack(spacing: 12) {
                            OneBoxButton("危险入口", variant: .danger) {}
                            OneBoxButton("文字按钮", variant: .plain) {}
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        OneBoxButton("危险入口", variant: .danger) {}
                        OneBoxButton("文字按钮", variant: .plain) {}
                    }
                }
                ViewThatFits(in: .horizontal) {
                    GlassGroup(spacing: 12) {
                        HStack(spacing: 12) {
                            OneBoxButton("做多", variant: .rise, fullWidth: true) {}
                            OneBoxButton("做空", variant: .fall, fullWidth: true) {}
                        }
                    }
                    VStack(spacing: 12) {
                        OneBoxButton("做多", variant: .rise, fullWidth: true) {}
                        OneBoxButton("做空", variant: .fall, fullWidth: true) {}
                    }
                }
                OneBoxButton("处理中", isLoading: true, fullWidth: true) {}
                OneBoxButton("不可用", variant: .secondary, fullWidth: true) {}
                    .disabled(true)
                OneBoxButton("小号按钮", variant: .secondary, size: .small) {}
                TwoStepButton("重启服务器", confirmTitle: "确认重启", variant: .danger) {
                    toasts.success("已发出重启请求")
                }
            }
        }

        // MARK: 输入框

        private var fields: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("输入框", subtitle: "输入的值一律直接显示")
                OneBoxTextField(
                    "服务器地址", text: $address, placeholder: "https://box.example.test",
                    hint: "公网域名用 https，家里的内网口用 http://IP:端口", keyboard: .URL, identifier: "gallery.address")
                OneBoxTextField(
                    "邮箱", text: $email, error: "邮箱格式不对", keyboard: .emailAddress, contentType: .emailAddress,
                    identifier: "gallery.email")
                OneBoxTextField(
                    "验证码", text: $code, placeholder: "6 位数字", keyboard: .numberPad, contentType: .oneTimeCode,
                    maxLength: 6, identifier: "gallery.code")
                OneBoxTextField("数量", text: $amount, keyboard: .decimalPad, identifier: "gallery.amount") {
                    Text("张")
                        .foregroundStyle(.inkSoft)
                        .padding(.trailing, 12)
                }
                OneBoxTextArea("配置", text: $json, rows: 3, mono: true, identifier: "gallery.json")
            }
        }

        // MARK: 分组列表

        private var grouped: some View {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SectionHeader("分组列表", subtitle: "圆角容器加行间发丝线，小标题与脚注在容器外面")
                GroupedSection("账户", footer: "分组外的小标题与脚注用 footnote、灰色。") {
                    GroupedRow("邮箱", value: "me@example.test", systemImage: "envelope")
                    GroupedRow(
                        "服务器", subtitle: "最近一次连接成功", value: "box.example.test", systemImage: "server.rack")
                    GroupedToggleRow("推送提醒", subtitle: "金叉死叉时通知我", isOn: $notify)
                        .accessibilityIdentifier("gallery.toggle")
                    Button {
                        toasts.info("点了一行")
                    } label: {
                        GroupedRow("带箭头的行", subtitle: "整行都能点，按下时整行变灰", showsChevron: true)
                    }
                    .buttonStyle(.groupedRow)
                    .accessibilityIdentifier("gallery.row.tap")
                    GroupedButtonRow("清空缓存", systemImage: "trash", tone: .danger) {
                        toasts.info("已清空缓存")
                    }
                    .accessibilityIdentifier("gallery.row.danger")
                }
            }
        }

        // MARK: 卡片与标签

        private var cards: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("卡片、标签与提示块") {
                    OneBoxButton("刷新", systemImage: "arrow.clockwise", variant: .secondary, size: .small) {}
                }
                OneBoxCard {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("卡片")
                            .font(Typography.cardTitle)
                            .foregroundStyle(.ink)
                        Text("不透明的 surface 底、大圆角，是平的：没有描边也没有阴影。")
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Spacing.sm) { chips }
                            VStack(alignment: .leading, spacing: Spacing.sm) { chips }
                        }
                    }
                }
                EmptyHint("还没有内容，点上面的「刷新」试试。")
                InlineAlert(title: "加载失败", message: "服务暂时不可用（HTTP 503）", retry: {})
            }
        }

        @ViewBuilder private var chips: some View {
            Chip("普通")
            Chip("强调", tone: .accent)
            Chip("正常", tone: .success)
            Chip("注意", tone: .warning)
            Chip("失败", tone: .danger)
        }

        // MARK: 读数据的几种状态

        private var loadStates: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("读数据的状态")
                LoadStateView(LoadState<String>.loading) { Text($0) }
                LoadStateView(LoadState<String>.failed("网络连接失败，请检查网络后重试"), failureTitle: "监控读不到", retry: {}) {
                    Text($0)
                }
                // 提示放进卡片里不再自己画底，免得卡片套卡片。
                OneBoxCard {
                    LoadStateView(
                        LoadState<String>.failed("网络连接失败，请检查网络后重试"), failureTitle: "卡片里的失败", retry: {}
                    ) { Text($0) }
                }
                LoadStateView(LoadState<[String]>.loaded([]), emptyText: "还没有记录", isEmpty: { $0.isEmpty }) { _ in
                    EmptyView()
                }
                LoadStateView(LoadState<String>.loaded("内容照旧显示"), refreshFailed: true) { value in
                    OneBoxCard { Text(value).foregroundStyle(.ink) }
                }
            }
        }

        // MARK: 空状态

        private var emptyStates: some View {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SectionHeader("空状态", subtitle: "整页或整块没有内容时：图标、标题、说明与下一步")
                OneBoxCard {
                    EmptyState(
                        systemImage: "tray", title: "还没有持仓", message: "点右上角的「+」添加第一只基金。",
                        actionTitle: "添加基金"
                    ) { toasts.info("去添加") }
                }
            }
        }

        // MARK: 图标与远程图片

        private var imagery: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("图标与远程图片", subtitle: "最后一个图标是包里没有图标时的退路")
                HStack(spacing: 8) {
                    ForEach(["files", "monitor", "rewards", "fund", "binance", "no-such-tool"], id: \.self) {
                        AppIconView(toolID: $0, size: 48)
                    }
                }
                HStack(spacing: 12) {
                    RemoteImage(path: "/gallery/ok.png")
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    RemoteImage(path: "/gallery/missing.png")
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    Text("左：取到的图；右：取失败的占位")
                        .font(.footnote)
                        .foregroundStyle(.inkSoft)
                }
            }
        }

        // MARK: 提示

        private var toastSection: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("提示", subtitle: "最多三条，相同的不重复，点右侧的叉可关闭")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { toastButtons }
                    VStack(alignment: .leading, spacing: 8) { toastButtons }
                }
            }
        }

        @ViewBuilder private var toastButtons: some View {
            OneBoxButton("成功提示", variant: .secondary, size: .small) { toasts.success("已保存") }
            OneBoxButton("信息提示", variant: .secondary, size: .small) { toasts.info("正在同步，请稍等") }
            OneBoxButton("错误提示", variant: .secondary, size: .small) { toasts.error("网络连接失败，请检查网络后重试") }
        }

        // MARK: 玻璃

        private var glass: some View {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("液态玻璃", subtitle: "只给浮在页面之上的东西")
                ZStack {
                    LinearGradient(
                        colors: [Token.accent, Token.fundSp500, Token.fundRussell], startPoint: .topLeading,
                        endPoint: .bottomTrailing)
                    VStack(spacing: 16) {
                        Text("浮在页面之上的面板")
                            .font(.subheadline)
                            .foregroundStyle(.ink)
                            .padding(16)
                            .glassPanel()
                        GlassGroup(spacing: 12) {
                            HStack(spacing: 12) {
                                Button {
                                    toasts.info("悬浮按钮")
                                } label: {
                                    Image(systemName: "plus")
                                }
                                .buttonStyle(.floating)
                                .accessibilityLabel("添加")
                                Button {
                                    toasts.info("悬浮按钮")
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(.floating)
                                .accessibilityLabel("刷新")
                            }
                        }
                    }
                    .padding(24)
                }
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    /// Swatch 是一个色块加名字。
    private struct Swatch: View {
        let name: String
        let color: Color

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(color)
                    .frame(height: 36)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(Token.line, lineWidth: 1)
                    }
                Text(name)
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// RadiusSample 是一档圆角的样子，名字写在块里。
    private struct RadiusSample: View {
        let name: String
        let radius: CGFloat

        var body: some View {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.surface)
                .frame(height: 56)
                .overlay {
                    Text(name)
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                }
        }
    }
#endif
