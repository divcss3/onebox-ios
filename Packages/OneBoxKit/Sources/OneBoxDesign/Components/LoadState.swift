import OneBoxCore
import SwiftUI

/// LoadState 是一份要从服务器读的数据所处的状态，对应 Web 各页「正在加载 → 失败带重试 → 有数据」的约定。
/// 空状态不是第四个 case：有数据但内容为空，由 `LoadStateView` 的 `isEmpty` 判断。
public enum LoadState<Value> {
    case loading
    case failed(String)
    case loaded(Value)
}

extension LoadState: Sendable where Value: Sendable {}
extension LoadState: Equatable where Value: Equatable {}

extension LoadState {
    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    public var value: Value? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    public var failureMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }

    /// restart 是用户点了「重试」或页面要重新读：失败态回到加载中；已有数据的保持原样，
    /// 在后台刷新，不让内容闪成「正在加载…」。
    public mutating func restart() {
        if case .failed = self { self = .loading }
    }

    /// finish 把一次读取的结果记进来。成功就是有数据；失败时原来没有数据就进入失败态（用服务器的原话，没有就是兜底文案）；
    /// 原来有数据就留着旧数据（过期的内容比一片空白有用），并返回 true，让调用方告知「暂时刷新不了」。
    @discardableResult
    public mutating func finish(_ result: Result<Value, any Error>) -> Bool {
        switch result {
        case .success(let value):
            self = .loaded(value)
            return false
        case .failure(let error):
            if case .loaded = self { return true }
            self = .failed(describeError(error))
            return false
        }
    }
}

/// LoadMessages 是读数据的几种状态上固定的字，与 Web 逐字一致（`scripts/ios-contract.test.mjs` 守着）。
/// 公开出来是给用 `List` 自己摆四种状态的页面用的（`LoadStateView` 是一个整体，放不进 `List` 的行里），别手抄。
public enum LoadMessages {
    public static let loading = "正在加载…"
    public static let staleNote = "暂时刷新不了，下面显示的是上一次取到的内容。"
}

/// StaleNote 说一句「读到的内容可能已经旧了」或别的需要留意的事：一个图标加一句话，淡橙色是提醒、不是故障（故障是 `InlineAlert` 的淡红）。
/// 单独摆在页面上时是一块淡橙底的圆角提示，不像读数卡；放进 `OneBoxCard` 或 `GroupedSection` 时容器已经是一块底，
/// 就只剩图标与文字。`identifier` 给界面测试认（读数过期等别的缘由的提示传自己的），`systemImage` 默认是「过期」的钟，
/// 配置警告之类不是过期的提醒换成别的符号。
public struct StaleNote: View {
    private let text: String
    private let systemImage: String
    private let identifier: String
    @Environment(\.isInsideSurface) private var isInsideSurface

    public init(
        _ text: String = LoadMessages.staleNote, systemImage: String = "clock.badge.exclamationmark",
        identifier: String = "loadState.stale"
    ) {
        self.text = text
        self.systemImage = systemImage
        self.identifier = identifier
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Image(systemName: systemImage)
                .font(Typography.icon)
                .foregroundStyle(.warning)
                .accessibilityHidden(true)
            Text(text)
                .font(Typography.rowDetail)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
        }
        .padding(isInsideSurface ? 0 : Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Token.warning.opacity(isInsideSurface ? 0 : 0.12), in: .rect(cornerRadius: Radius.card))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// LoadStateView 把四种状态摆出来：加载中是骨架（`LoadingPlaceholder`，读屏读作 `正在加载…`）；失败是带「重试」的提示；
/// 有数据但为空是一句话（要图标与按钮的整块空状态传 `empty`，用 `EmptyState`）；有数据就是内容。
/// 刷新失败而留着旧数据时，内容上方多一行「暂时刷新不了」。
public struct LoadStateView<Value, Content: View, Empty: View>: View {
    private let state: LoadState<Value>
    private let failureTitle: String
    private let isEmpty: (Value) -> Bool
    private let refreshFailed: Bool
    private let retry: (@MainActor () -> Void)?
    private let empty: Empty
    private let content: (Value) -> Content

    public init(
        _ state: LoadState<Value>, failureTitle: String = "加载失败", isEmpty: @escaping (Value) -> Bool = { _ in false },
        refreshFailed: Bool = false, retry: (@MainActor () -> Void)? = nil, @ViewBuilder empty: () -> Empty,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.state = state
        self.failureTitle = failureTitle
        self.isEmpty = isEmpty
        self.refreshFailed = refreshFailed
        self.retry = retry
        self.empty = empty()
        self.content = content
    }

    public var body: some View {
        switch state {
        case .loading:
            LoadingPlaceholder()
        case .failed(let message):
            InlineAlert(title: failureTitle, message: message, retry: retry)
        case .loaded(let value):
            VStack(alignment: .leading, spacing: Spacing.md) {
                if refreshFailed {
                    StaleNote()
                }
                if isEmpty(value) {
                    empty
                } else {
                    content(value)
                }
            }
        }
    }
}

extension LoadStateView where Empty == EmptyHint {
    /// 为空时只有一句话（卡片里「这一小段没有数据」）。
    public init(
        _ state: LoadState<Value>, failureTitle: String = "加载失败", emptyText: String = "还没有内容",
        isEmpty: @escaping (Value) -> Bool = { _ in false }, refreshFailed: Bool = false,
        retry: (@MainActor () -> Void)? = nil, @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.init(
            state, failureTitle: failureTitle, isEmpty: isEmpty, refreshFailed: refreshFailed, retry: retry,
            empty: { EmptyHint(emptyText) }, content: content)
    }
}
