import Foundation
import OneBoxDesign
import OneBoxTestSupport
import Testing
import UIKit

@testable import ToolV2ex

@MainActor
private final class CancelableImageLoad {
    private var continuation: CheckedContinuation<UIImage, Error>?
    private(set) var callCount = 0
    private(set) var canceledCount = 0
    private(set) var lastMaxPixel: Int?
    var pending: Bool { continuation != nil }

    func load(url: URL, maxPixel: Int) async throws -> UIImage {
        callCount += 1
        lastMaxPixel = maxPixel
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    self.continuation = continuation
                }
            }
        } onCancel: {
            Task { @MainActor in
                self.cancel()
            }
        }
    }

    private func cancel() {
        guard let continuation else { return }
        self.continuation = nil
        canceledCount += 1
        continuation.resume(throwing: CancellationError())
    }

    func succeed(_ image: UIImage) {
        let current = continuation
        continuation = nil
        current?.resume(returning: image)
    }

    func fail(_ error: Error) {
        let current = continuation
        continuation = nil
        current?.resume(throwing: error)
    }
}

extension V2exExternalImageModel.Phase {
    fileprivate var isIdle: Bool {
        if case .idle = self { true } else { false }
    }
    fileprivate var isLoading: Bool {
        if case .loading = self { true } else { false }
    }
    fileprivate var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
    fileprivate var loadedImage: UIImage? {
        if case .loaded(let image) = self { image } else { nil }
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exExternalImageModelTests {
    private let url = URL(string: "https://example.test/a.png")!

    @Test("离屏时不加载：只有可见回调才发起请求")
    func offscreenDoesNotLoad() {
        let stub = CancelableImageLoad()
        let model = V2exExternalImageModel(url: url, maxPixel: { 600 }, load: stub.load)
        #expect(model.phase.isIdle)
        #expect(stub.callCount == 0)
        model.setVisible(false)
        #expect(stub.callCount == 0)
        #expect(model.phase.isIdle)
    }

    @Test("可见时加载并记下宽高比；离屏立即取消、释放图片并保留宽高比")
    func stopsAndReleasesWhenOffscreen() async throws {
        let stub = CancelableImageLoad()
        let model = V2exExternalImageModel(url: url, maxPixel: { 600 }, load: stub.load)
        model.setVisible(true)
        #expect(await eventually { stub.pending })
        #expect(stub.lastMaxPixel == 600)
        #expect(model.phase.isLoading)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100), format: format).image { context in
            UIColor(Token.accent).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
        }
        stub.succeed(image)
        #expect(await eventually { model.phase.loadedImage != nil })
        #expect(model.aspectRatio == 2)

        model.setVisible(false)
        #expect(model.phase.isIdle, "离屏后不再持有图片")
        #expect(model.aspectRatio == 2, "宽高比留着，占位高度不跳")
        #expect(stub.callCount == 1)

        // 再次可见时用缓存的尺寸重新加载；加载中取消也要把任务停掉且不算失败。
        model.setVisible(true)
        #expect(await eventually { stub.pending })
        #expect(stub.callCount == 2)
        model.setVisible(false)
        #expect(await eventually { stub.canceledCount == 1 })
        await Task.yield()
        #expect(model.phase.isIdle)
    }

    @Test("失败进入 failed；加载中取消不算失败")
    func failureAndCancellation() async {
        let stub = CancelableImageLoad()
        let model = V2exExternalImageModel(url: url, maxPixel: { 300 }, load: stub.load)
        model.setVisible(true)
        #expect(await eventually { stub.pending })
        stub.fail(V2exExternalImageError.decodeFailed)
        #expect(await eventually { model.phase.isFailed })
        #expect(model.phase.isFailed)
        #expect(stub.callCount == 1)

        // 失败态下重复的可见回调不再重试。
        model.setVisible(true)
        #expect(stub.callCount == 1)

        // 离屏回到 idle，再可见才重新加载。
        model.setVisible(false)
        #expect(model.phase.isIdle)
        model.setVisible(true)
        #expect(await eventually { stub.pending })
        #expect(stub.callCount == 2)
        // 直接取消当前任务：不应落成失败态。
        model.setVisible(false)
        #expect(await eventually { stub.canceledCount == 1 })
        await Task.yield()
        #expect(!model.phase.isFailed)
        #expect(model.phase.isIdle)
    }
}
