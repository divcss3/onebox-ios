import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// FilesEditorModel 管单个文本文件的读取、编辑与覆盖保存，行为对齐 Web 的 `EditFileDialog.vue`。
/// 每次打开都造一个新的：不带着上一次没保存的草稿。
@MainActor @Observable
public final class FilesEditorModel: Identifiable {
    public let file: FileItem
    public private(set) var loadState: LoadState<String> = .loading
    public var draft = ""
    public private(set) var saving = false

    private let api: any FilesAPI
    private let context: ToolContext
    private let onSaved: @MainActor (FileItem) -> Void

    /// id 给 `sheet(item:)` 认「这是同一个对话框」用；每次打开都是新的。
    public nonisolated let id = UUID()

    public init(
        file: FileItem, api: any FilesAPI, context: ToolContext,
        onSaved: @escaping @MainActor (FileItem) -> Void
    ) {
        self.file = file
        self.api = api
        self.context = context
        self.onSaved = onSaved
    }

    /// validationMessage 是输入框下方的错误：清空内容时不能保存，与 Web 和上传规则一致。
    public var validationMessage: String? {
        draft.isEmpty ? FilesMessages.emptyContent : nil
    }

    /// canSave 为真时导航栏的保存按钮可点：内容读出来了、不在保存途中、也没有被清空。
    public var canSave: Bool {
        guard case .loaded = loadState else { return false }
        return !saving && draft != ""
    }

    /// load 读出服务器上的内容；失败进入失败态，由弹层里的重试再调。
    public func load() async {
        if case .loaded = loadState { return }
        loadState = .loading
        do {
            let text = try await api.readContent(name: file.name)
            draft = text
            loadState = .loaded(text)
        } catch is CancellationError {
            return
        } catch {
            loadState = .failed(describeError(error))
        }
    }

    /// save 把草稿覆盖回原文件：成功提示「已保存」、把更新后的记录交给列表并返回 true；
    /// 失败由 `context.perform` 弹服务器的话，草稿与弹层都留着，返回 false。
    @discardableResult
    public func save() async -> Bool {
        guard canSave else { return false }
        if FilesEditing.isTooLarge(draft) {
            context.toasts.error(FilesMessages.editTooLarge)
            return false
        }
        saving = true
        defer { saving = false }
        guard
            let updated = await context.perform({
                try await self.api.saveContent(name: self.file.name, content: self.draft)
            })
        else { return false }
        context.toasts.success(FilesMessages.saved)
        onSaved(updated)
        return true
    }
}
