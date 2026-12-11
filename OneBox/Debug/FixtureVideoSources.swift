#if DEBUG
    import Foundation
    import OneBoxShell
    import SwiftUI
    import ToolWeizhang

    /// FixtureVideoSources 给夹具模式里的违章举报页多放两个来源：「示例视频」与「示例车牌图」。
    /// 系统的相册、文件选择器与剪贴板跑在别的进程里，界面测试够不着；有了它们，选视频之后的上传、识别、截图与保存，
    /// 以及车牌图的识别，才能在没有人手的模拟器里走一遍。
    /// 视频是 `Fixtures/weizhang/sample-drive.mp4`：几 KB 的小片子，画面里画着假的水印，生成办法见 `docs/ios.md`；
    /// 车牌图是 `Fixtures/weizhang/sample-plate.png`：一块画出来的假车牌。
    /// 只在 Debug 里存在：Release 的菜单里只有相册与「文件」，车牌也只有粘贴与相册。
    enum FixtureVideoSources {
        static let sample = ExtraVideoSource(
            id: "sample", title: "示例视频", systemImage: "play.rectangle",
            load: {
                guard
                    let url = Bundle.main.url(
                        forResource: "sample-drive", withExtension: "mp4", subdirectory: "Fixtures/weizhang")
                else { throw CocoaError(.fileNoSuchFile) }
                let copy = try TempVideoStore.adopt(url, as: "sample-drive.mp4", move: false)
                // 修改时间写死：每次选都是「同一个文件」，与真实视频被再次选中时的情形一致。
                return try PickedVideo(
                    copy: copy, name: "sample-drive.mp4", modified: Date(timeIntervalSince1970: 1_796_000_000))
            })

        static let samplePlate = ExtraPlateSource(
            id: "samplePlate", title: "示例车牌图", systemImage: "rectangle.and.text.magnifyingglass",
            load: {
                guard
                    let url = Bundle.main.url(
                        forResource: "sample-plate", withExtension: "png", subdirectory: "Fixtures/weizhang")
                else { throw CocoaError(.fileNoSuchFile) }
                // 和真实的图一样走一遍统一成 JPEG 的那一步。
                return try PlateImage.prepare(try Data(contentsOf: url))
            })

        /// install 给违章举报的根视图套上额外的来源；别的应用原样返回。
        static func install(on descriptor: ToolDescriptor) -> ToolDescriptor {
            guard descriptor.meta.id == "weizhang" else { return descriptor }
            let makeRoot = descriptor.makeRoot
            return ToolDescriptor(
                meta: descriptor.meta,
                makeRoot: {
                    AnyView(
                        makeRoot()
                            .environment(\.weizhangExtraVideoSources, [sample])
                            .environment(\.weizhangExtraPlateSources, [samplePlate]))
                })
        }
    }
#endif
