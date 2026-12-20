import SwiftUI

/// ViewerStageHandle 是 SwiftUI 一侧通向 UIKit 舞台的一根线：缩略图条要命令舞台跳页，返回键要命令它收起。
@MainActor
final class ViewerStageHandle {
    weak var controller: PhotoTransitionController?

    func go(to position: Int, animated: Bool) { controller?.go(to: position, animated: animated) }

    func close() { controller?.close() }
}

/// PhotoTransitionView 把 UIKit 的舞台（`PhotoTransitionController`）放进 SwiftUI。
/// 舞台只创建一次；SwiftUI 状态变化时只经 `update` 同步控件层、沉浸态与信息卡片，从不重建，也不碰飞行与拖动中的照片。
struct PhotoTransitionView: UIViewControllerRepresentable {
    let items: [MediaItem]
    let startIndex: Int
    let images: PlacesImages?
    let sourceFrame: (String) -> CGRect?
    let label: (MediaItem) -> String
    let events: PhotoTransitionController.Events
    let handle: ViewerStageHandle
    let regions: ChromeRegions
    let chrome: AnyView
    let showsInfo: Bool
    let hidesChrome: Bool
    let playerActive: Bool

    func makeUIViewController(context: Context) -> PhotoTransitionController {
        let controller = PhotoTransitionController(
            items: items, startIndex: startIndex, images: images, sourceFrame: sourceFrame, label: label,
            events: events, regions: regions, chrome: chrome)
        handle.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: PhotoTransitionController, context: Context) {
        controller.update(chrome: chrome, showsInfo: showsInfo, hidesChrome: hidesChrome, playerActive: playerActive)
    }
}
