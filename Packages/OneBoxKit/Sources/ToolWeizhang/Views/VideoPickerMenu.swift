import OneBoxCore
import OneBoxDesign
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// ExtraVideoSource 是「选择视频」菜单里除相册与「文件」之外多出来的一个来源。
/// 系统的相册与文件选择器跑在别的进程里，界面测试够不着它们；Debug 的夹具模式借这个入口放进一段自带的示例视频，
/// 让选视频之后的整条流程能在没有人手的模拟器里跑一遍。正式运行时环境里没有它，菜单里只有前两项。
public struct ExtraVideoSource: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String
    /// load 把这个来源的视频落到临时目录，给出选好的视频。
    public let load: @Sendable () async throws -> PickedVideo

    public init(
        id: String, title: String, systemImage: String, load: @escaping @Sendable () async throws -> PickedVideo
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.load = load
    }
}

extension EnvironmentValues {
    @Entry public var weizhangExtraVideoSources: [ExtraVideoSource] = []
}

/// VideoPickerMenu 是导航栏右侧「更多操作」菜单里的「选择视频」子菜单：点开选「照片与视频」或「文件」。
/// 菜单里只置位两个开关，真正的系统选择器挂在页面上（见 `videoImporter`）：菜单项在菜单收起时就被拆掉，
/// 挂在它身上的选择器会跟着消失。
struct VideoPickerMenu: View {
    let model: VideoIntakeModel
    @Binding var showsPhotos: Bool
    @Binding var showsFiles: Bool

    @Environment(\.weizhangExtraVideoSources) private var extraSources

    var body: some View {
        Menu {
            Button {
                showsPhotos = true
            } label: {
                Label(WeizhangMessages.pickFromPhotos, systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("weizhang.pick.photos")
            Button {
                showsFiles = true
            } label: {
                Label(WeizhangMessages.pickFromFiles, systemImage: "folder")
            }
            .accessibilityIdentifier("weizhang.pick.files")
            ForEach(extraSources) { source in
                Button {
                    Task { await model.importVideo { try await source.load() } }
                } label: {
                    Label(source.title, systemImage: source.systemImage)
                }
                .accessibilityIdentifier("weizhang.pick.\(source.id)")
            }
        } label: {
            Label(WeizhangMessages.pickVideo, systemImage: "video.badge.plus")
        }
        .disabled(model.isImporting)
        .accessibilityIdentifier("weizhang.pick")
    }
}

extension View {
    /// videoImporter 把相册与「文件」两个系统选择器挂在这个视图上，由 `VideoPickerMenu` 置位开关来打开。
    /// 选中的视频先落到本 App 的临时目录（见 `TempVideoStore`），再交给 `VideoIntakeModel`：
    /// 上传要花很久、取首帧要反复读，都不能一直占着相册的导出或别的应用的文件。
    func videoImporter(model: VideoIntakeModel, showsPhotos: Binding<Bool>, showsFiles: Binding<Bool>) -> some View {
        modifier(VideoImporter(model: model, showsPhotos: showsPhotos, showsFiles: showsFiles))
    }
}

private struct VideoImporter: ViewModifier {
    let model: VideoIntakeModel
    @Binding var showsPhotos: Bool
    @Binding var showsFiles: Bool

    @State private var photoItem: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            // `.current` 不让系统为了兼容性重新编码：行车记录仪的 H.265 视频转码要好几分钟，还会换掉原始文件。
            .photosPicker(
                isPresented: $showsPhotos, selection: $photoItem, matching: .videos, preferredItemEncoding: .current
            )
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.movie]) { result in
                guard case .success(let url) = result else { return }
                Task { await importFile(url) }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task { await model.importVideo { try await Self.export(item) } }
            }
    }

    /// importFile 把「文件」里选的视频拷进来。安全范围的访问只在这一段里有效；大小在拷之前就量一下，太大的不必白拷几 GB。
    private func importFile(_ url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        if let size = values?.fileSize, !model.admit(size: Int64(size)) { return }
        await model.importVideo {
            let copy = try TempVideoStore.adopt(url, as: url.lastPathComponent, move: false)
            // 修改时间取原文件的：同一个文件再选一次，服务器要靠不变的修改时间认出它、接着传。
            return try PickedVideo(copy: copy, name: url.lastPathComponent, modified: values?.contentModificationDate)
        }
    }

    /// export 把相册里选的项导出到临时目录；不把动辄数百 MB 的视频读进内存。
    private static func export(_ item: PhotosPickerItem) async throws -> PickedVideo? {
        try await item.loadTransferable(type: PickedMovie.self)?.video
    }
}

/// PickedMovie 经 `FileRepresentation` 把相册里的视频落到本 App 的临时目录。
private struct PickedMovie: Transferable {
    let video: PickedVideo

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let name = received.file.lastPathComponent
            let modified = try? received.file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
            // 相册导出的临时文件本来就是给我们的，搬进来省一份拷贝；原文件还在别人手里时才拷。
            let url = try TempVideoStore.adopt(received.file, as: name, move: !received.isOriginalFile)
            return PickedMovie(video: try PickedVideo(copy: url, name: name, modified: modified))
        }
    }
}
