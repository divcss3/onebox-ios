import CryptoKit
import Foundation
import ImageIO
import Synchronization
import UIKit
import UniformTypeIdentifiers

/// V2exExternalImageError 是外链直连失败的几类原因：只用来区分失败与取消，不把地址写进日志或文案。
enum V2exExternalImageError: Error, Equatable, Sendable {
    case invalidURL
    case tooLarge
    case badStatus(Int)
    case downloadFailed
    case decodeFailed
}

/// V2exImageSizing 定外链图片解码后的最大像素尺寸：按屏幕宽度与屏幕倍率算，最长边不超过 1200，避免把几十 MP 的原图整张解进内存。
enum V2exImageSizing {
    static let maxPixelDimension = 1200

    static func maxPixelSize(screenWidth: CGFloat, scale: CGFloat, cap: Int = maxPixelDimension) -> Int {
        let points = max(screenWidth, 0) * max(scale, 0)
        let pixels = Int(points.rounded(.up))
        return min(max(pixels, 1), max(cap, 1))
    }

    @MainActor
    static func currentMaxPixel() -> Int {
        let screen = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen }
            .first
        let width = screen?.bounds.width ?? 393
        let scale = screen?.scale ?? 3
        return maxPixelSize(screenWidth: width, scale: scale)
    }
}

/// V2exExternalImageLoader 下载并显示 V2EX 详情页的外链图片：
/// 用独立的临时 URLSession（不带任何 OneBox 凭据与 Cookie），限制大小与超时，下载到临时文件后由 ImageIO 下采样；
/// 内存只缓存下采样后的图（NSCache 限 32 MB），磁盘同样只存下采样后的图并限制总量。
@MainActor
public final class V2exExternalImageLoader {
    static let requestTimeout: TimeInterval = 15
    static let resourceTimeout: TimeInterval = 30
    static let maxFileBytes = 10 * 1024 * 1024
    static let memoryCostLimit = 32 * 1024 * 1024
    static let diskCostLimit = 64 * 1024 * 1024
    static let maxConcurrentDownloads = 2
    static let shared = V2exExternalImageLoader()

    private let session: URLSession
    private let memoryCache = NSCache<NSString, UIImage>()
    private let disk: V2exExternalImageDiskCache
    private let limiter: V2exDownloadLimiter
    private let maxFileBytes: Int

    public convenience init(configuration: URLSessionConfiguration = .ephemeral, cacheDirectory: URL? = nil) {
        self.init(
            configuration: configuration,
            cacheDirectory: cacheDirectory ?? Self.defaultCacheDirectory(),
            maxFileBytes: Self.maxFileBytes,
            memoryLimit: Self.memoryCostLimit,
            diskLimit: Self.diskCostLimit,
            maxConcurrentDownloads: Self.maxConcurrentDownloads)
    }

    init(
        configuration: URLSessionConfiguration,
        cacheDirectory: URL,
        maxFileBytes: Int,
        memoryLimit: Int,
        diskLimit: Int,
        maxConcurrentDownloads: Int
    ) {
        let effective = Self.makeConfiguration(from: configuration)
        session = URLSession(configuration: effective)
        self.maxFileBytes = max(1, maxFileBytes)
        memoryCache.totalCostLimit = max(1, memoryLimit)
        disk = V2exExternalImageDiskCache(directory: cacheDirectory, limitBytes: max(1, diskLimit))
        limiter = V2exDownloadLimiter(limit: max(1, maxConcurrentDownloads))
    }

    /// makeConfiguration 从传入的配置复制一份，并强制关掉 Cookie、缓存与连通性等待，设上超时：
    /// 外链图片是第三方站点，不能借系统的 Cookie 库或缓存带出任何状态。
    static func makeConfiguration(from base: URLSessionConfiguration) -> URLSessionConfiguration {
        let configuration = (base.copy() as? URLSessionConfiguration) ?? .ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        return configuration
    }

    static func defaultCacheDirectory() -> URL {
        let base =
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("v2ex-external-images", isDirectory: true)
    }

    var configuration: URLSessionConfiguration { session.configuration }

    var memoryCacheTotalCostLimit: Int { memoryCache.totalCostLimit }

    func cachedImage(for url: URL, maxPixel: Int) -> UIImage? {
        memoryCache.object(forKey: Self.cacheKey(for: url, maxPixel: maxPixel) as NSString)
    }

    /// image 返回按 `maxPixel` 下采样后的外链图片；失败抛 V2exExternalImageError，取消抛 CancellationError。
    func image(for url: URL, maxPixel: Int) async throws -> UIImage {
        guard V2exImageURL.directURL(url.absoluteString) != nil else {
            throw V2exExternalImageError.invalidURL
        }
        try Task.checkCancellation()
        let pixel = max(1, maxPixel)
        let key = Self.cacheKey(for: url, maxPixel: pixel)
        if let cached = memoryCache.object(forKey: key as NSString) {
            return cached
        }
        if let data = await disk.data(for: key) {
            try Task.checkCancellation()
            if let decoded = await V2exExternalImageDecoder.decodeCached(data: data) {
                try Task.checkCancellation()
                memoryCache.setObject(decoded.image, forKey: key as NSString, cost: decoded.cost)
                return decoded.image
            }
            await disk.remove(key: key)
        }
        try Task.checkCancellation()
        try await limiter.acquire()
        let decoded: V2exExternalImageDecoder.Output
        do {
            try Task.checkCancellation()
            let file = try await downloadToTemporaryFile(url: url)
            defer { try? FileManager.default.removeItem(at: file) }
            decoded = try await V2exExternalImageDecoder.decode(fileURL: file, maxPixel: pixel)
            try Task.checkCancellation()
        } catch {
            await limiter.release()
            throw Self.normalize(error)
        }
        await limiter.release()
        memoryCache.setObject(decoded.image, forKey: key as NSString, cost: decoded.cost)
        try Task.checkCancellation()
        await disk.store(decoded.encoded, for: key)
        return decoded.image
    }

    private func downloadToTemporaryFile(url: URL) async throws -> URL {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = Self.requestTimeout
        let delegate = V2exDownloadLimitDelegate(limit: Int64(maxFileBytes))
        let location: URL
        let response: URLResponse
        do {
            (location, response) = try await session.download(for: request, delegate: delegate)
        } catch {
            if delegate.didExceedLimit {
                throw V2exExternalImageError.tooLarge
            }
            throw error
        }
        guard let http = response as? HTTPURLResponse else {
            try? FileManager.default.removeItem(at: location)
            throw V2exExternalImageError.downloadFailed
        }
        guard (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: location)
            throw V2exExternalImageError.badStatus(http.statusCode)
        }
        if delegate.didExceedLimit {
            try? FileManager.default.removeItem(at: location)
            throw V2exExternalImageError.tooLarge
        }
        if let size = (try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
            guard size > 0 else {
                try? FileManager.default.removeItem(at: location)
                throw V2exExternalImageError.downloadFailed
            }
            guard size <= maxFileBytes else {
                try? FileManager.default.removeItem(at: location)
                throw V2exExternalImageError.tooLarge
            }
        }
        // URLSession 交回的临时文件可能在任务收尾时被清掉，先挪到自己的临时文件里再交给 ImageIO 读。
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(
            "v2ex-external-\(UUID().uuidString).tmp")
        do {
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: location)
            throw V2exExternalImageError.downloadFailed
        }
        return destination
    }

    private static func normalize(_ error: Error) -> Error {
        if error is CancellationError || Task.isCancelled {
            return CancellationError()
        }
        if let error = error as? V2exExternalImageError {
            return error
        }
        return V2exExternalImageError.downloadFailed
    }

    static func cacheKey(for url: URL, maxPixel: Int) -> String {
        let raw = "\(url.absoluteString)#\(max(1, maxPixel))"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// V2exDownloadLimitDelegate 在下载写入超过上限时当场取消任务，避免把超大文件整份落到磁盘。
private final class V2exDownloadLimitDelegate: NSObject, URLSessionTaskDelegate, URLSessionDownloadDelegate,
    @unchecked Sendable
{
    private let limit: Int64
    private let exceeded = Mutex(false)

    init(limit: Int64) {
        self.limit = max(1, limit)
        super.init()
    }

    var didExceedLimit: Bool { exceeded.withLock { $0 } }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {
        // 异步 download(for:delegate:) 自己交出临时文件；这里只收进度，不在这里搬文件。
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesWritten > limit else { return }
        exceeded.withLock { $0 = true }
        downloadTask.cancel()
    }
}

/// V2exDownloadLimiter 把同时进行的下载限制在 `limit` 个，其余排队；排队时被取消的请求直接抛 CancellationError，不占名额。
actor V2exDownloadLimiter {
    private let limit: Int
    private var active = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    init(limit: Int) {
        self.limit = max(1, limit)
    }

    func waitingCount() -> Int { waiters.count }

    func acquire() async throws {
        try Task.checkCancellation()
        if active < limit {
            active += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    waiters.append((id, continuation))
                }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    private func cancel(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiters.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
    }

    func release() {
        if waiters.isEmpty {
            active = max(0, active - 1)
        } else {
            let waiter = waiters.removeFirst()
            waiter.continuation.resume()
        }
    }
}

/// V2exExternalImageDiskCache 只存下采样后的图片数据，文件名是地址与尺寸的 SHA-256，不把完整 URL 写进路径或日志；
/// 写入后按最近使用时间淘汰最旧的文件，总量不超过 `limitBytes`。
actor V2exExternalImageDiskCache {
    private let directory: URL
    private let limitBytes: Int

    init(directory: URL, limitBytes: Int) {
        self.directory = directory
        self.limitBytes = max(1, limitBytes)
    }

    func data(for key: String) -> Data? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return data
    }

    func store(_ data: Data, for key: String) {
        guard !data.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = fileURL(for: key)
            try data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
            trim()
        } catch {
            // 写缓存失败只意味着下次还要重新下载，不影响这次显示。
        }
    }

    func remove(key: String) {
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    private func fileURL(for key: String) -> URL {
        directory.appendingPathComponent(key)
    }

    private func trim() {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])
        else { return }
        var entries: [(url: URL, date: Date, size: Int)] = []
        var total = 0
        for file in files {
            let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let size = values?.fileSize ?? 0
            let date = values?.contentModificationDate ?? .distantPast
            entries.append((file, date, size))
            total += size
        }
        guard total > limitBytes else { return }
        let oldestFirst = entries.sorted {
            $0.date == $1.date ? $0.url.lastPathComponent < $1.url.lastPathComponent : $0.date < $1.date
        }
        for entry in oldestFirst where total > limitBytes {
            total -= entry.size
            try? FileManager.default.removeItem(at: entry.url)
        }
    }
}

/// V2exExternalImageDecoder 用 ImageIO 从临时文件按尺寸下采样（不完整解码原图），GIF 只取第 0 帧，
/// 解不出（如 SVG）就抛 decodeFailed；编码也只针对下采样后的图，供磁盘缓存保存。
enum V2exExternalImageDecoder {
    struct Output: Sendable {
        let image: UIImage
        let cost: Int
        let encoded: Data
    }

    @concurrent
    static func decode(fileURL: URL, maxPixel: Int) async throws -> Output {
        try Task.checkCancellation()
        let source = CGImageSourceCreateWithURL(
            fileURL as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        guard let source, CGImageSourceGetCount(source) > 0 else {
            throw V2exExternalImageError.decodeFailed
        }
        if let type = CGImageSourceGetType(source) as String?, type == UTType.svg.identifier {
            throw V2exExternalImageError.decodeFailed
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let cap = max(1, maxPixel)
        let originalMax = max(width, height)
        let thumbnailMax = originalMax > 0 ? min(cap, originalMax) : cap
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMax,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw V2exExternalImageError.decodeFailed
        }
        try Task.checkCancellation()
        let encoded = encode(cgImage)
        return Output(image: UIImage(cgImage: cgImage), cost: cost(of: cgImage), encoded: encoded)
    }

    @concurrent
    static func decodeCached(data: Data) async -> Output? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0,
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, options)
        else { return nil }
        return Output(image: UIImage(cgImage: cgImage), cost: cost(of: cgImage), encoded: data)
    }

    private static func cost(of image: CGImage) -> Int {
        image.bytesPerRow * image.height
    }

    private static func encode(_ image: CGImage) -> Data {
        let alpha = image.alphaInfo
        let hasAlpha =
            alpha == .premultipliedFirst || alpha == .premultipliedLast
            || alpha == .first || alpha == .last
        let type = hasAlpha ? UTType.png.identifier : UTType.jpeg.identifier
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type as CFString, 1, nil) else {
            return Data()
        }
        let properties: CFDictionary? =
            hasAlpha ? nil : ([kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return Data() }
        return output as Data
    }
}
