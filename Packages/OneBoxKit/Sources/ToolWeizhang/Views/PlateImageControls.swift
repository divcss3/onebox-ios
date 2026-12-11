import OneBoxCore
import OneBoxDesign
import PhotosUI
import SwiftUI

/// ExtraPlateSource 是「识别车牌」的图片来源里，除剪贴板与相册之外多出来的一个，作用同 `ExtraVideoSource`：
/// 剪贴板与相册选择器跑在别的进程里，界面测试够不着；Debug 的夹具模式借它放进一张自带的假车牌图，让车牌识别的整条流程能自动走一遍。
/// 正式运行时环境里没有它。
public struct ExtraPlateSource: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let load: @Sendable () async throws -> PlateImage

    public init(id: String, title: String, systemImage: String, load: @escaping @Sendable () async throws -> PlateImage)
    {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.load = load
    }
}

extension EnvironmentValues {
    @Entry public var weizhangExtraPlateSources: [ExtraPlateSource] = []
}

/// PlateImageControls 是车牌号输入框下面的两个入口：粘贴剪贴板里的车牌图，或者从相册里选一张。
/// Web 靠页面上的 `paste` 事件，手机上没有这个事件：用系统的粘贴按钮（点它不会弹「允许粘贴」的询问），再加相册。
/// 读出的图统一成 JPEG（见 `PlateImage`）交给 `ReportEditorModel.recognizePlate`，结果会填进车牌号与车牌类型。
struct PlateImageControls: View {
    let editor: ReportEditorModel
    let toasts: ToastCenter
    /// idPrefix 是这几个入口的标识符前缀：表单里与放大截图的弹层里各有一份，同时在无障碍树里时标识符不能重复。
    var idPrefix = "weizhang.form.carNum"

    @Environment(\.weizhangExtraPlateSources) private var extraSources
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm) { buttons }
            VStack(alignment: .leading, spacing: Spacing.sm) { buttons }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task { await recognize { try await item.loadTransferable(type: PlateImage.self) } }
        }
    }

    @ViewBuilder private var buttons: some View {
        PasteButton(payloadType: PlateImage.self) { images in
            guard let image = images.first else { return }
            Task { await recognize { image } }
        }
        .labelStyle(.titleAndIcon)
        .buttonBorderShape(.capsule)
        .tint(Token.accent)
        .accessibilityIdentifier("\(idPrefix).paste")
        PhotosPicker(selection: $photoItem, matching: .images, preferredItemEncoding: .current) {
            Label(WeizhangMessages.platePhotos, systemImage: "photo")
        }
        .buttonStyle(.glass)
        .foregroundStyle(.ink)
        .accessibilityIdentifier("\(idPrefix).photos")
        ForEach(extraSources) { source in
            Button {
                Task { await recognize { try await source.load() } }
            } label: {
                Label(source.title, systemImage: source.systemImage)
            }
            .buttonStyle(.glass)
            .foregroundStyle(.ink)
            .accessibilityIdentifier("\(idPrefix).\(source.id)")
        }
    }

    /// recognize 取到图再去识别；取不到图（读不出来、被取消）说明原因，识别本身的进展与失败由模型写在输入框下面。
    private func recognize(_ load: () async throws -> PlateImage?) async {
        do {
            guard let image = try await load() else { return }
            await editor.recognizePlate(image: image.data, contentType: image.contentType)
        } catch is CancellationError {
            return
        } catch {
            toasts.error(WeizhangMessages.plateImageUnreadable)
        }
    }
}
