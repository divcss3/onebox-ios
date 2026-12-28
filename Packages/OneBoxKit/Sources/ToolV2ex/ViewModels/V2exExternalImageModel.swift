import Foundation
import Observation
import UIKit

/// V2exExternalImageModel 管详情页里一张外链图片的加载状态：只有滚动到可见时才加载，离屏立即取消任务并放掉图片；
/// 图片的宽高比留着，离屏再回来时占位的高度不会跳。
@MainActor @Observable
final class V2exExternalImageModel {
    enum Phase {
        case idle
        case loading
        case loaded(UIImage)
        case failed
    }

    private(set) var phase: Phase = .idle
    private(set) var aspectRatio: CGFloat?

    private let url: URL
    private let maxPixel: @MainActor () -> Int
    private let loadImage: @MainActor (URL, Int) async throws -> UIImage
    @ObservationIgnored private var task: Task<Void, Never>?

    init(
        url: URL,
        maxPixel: @escaping @MainActor () -> Int = V2exImageSizing.currentMaxPixel,
        load: @escaping @MainActor (URL, Int) async throws -> UIImage
    ) {
        self.url = url
        self.maxPixel = maxPixel
        self.loadImage = load
    }

    convenience init(
        url: URL,
        loader: V2exExternalImageLoader,
        maxPixel: @escaping @MainActor () -> Int = V2exImageSizing.currentMaxPixel
    ) {
        self.init(url: url, maxPixel: maxPixel) { url, pixel in
            try await loader.image(for: url, maxPixel: pixel)
        }
    }

    isolated deinit {
        task?.cancel()
    }

    /// setVisible 由滚动可见性回调驱动：可见时开始加载，离屏时取消并释放显示的图片。
    func setVisible(_ visible: Bool) {
        if visible {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        guard task == nil, case .idle = phase else { return }
        phase = .loading
        let url = url
        let pixel = max(1, maxPixel())
        let load = loadImage
        task = Task { [weak self] in
            do {
                let image = try await load(url, pixel)
                guard !Task.isCancelled, let self else { return }
                self.finishLoaded(image)
            } catch {
                guard !Task.isCancelled, !(error is CancellationError), let self else { return }
                self.finishFailed()
            }
        }
    }

    private func finishLoaded(_ image: UIImage) {
        task = nil
        if image.size.width > 0, image.size.height > 0 {
            aspectRatio = image.size.width / image.size.height
        }
        phase = .loaded(image)
    }

    private func finishFailed() {
        task = nil
        phase = .failed
    }

    private func stop() {
        task?.cancel()
        task = nil
        // 离屏丢掉 UIImage 引用，只留下宽高比，回来时先按原高度摆占位。
        phase = .idle
    }
}
