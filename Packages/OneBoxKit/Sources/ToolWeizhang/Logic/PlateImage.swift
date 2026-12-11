import CoreTransferable
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// PlateImage 是交给服务器识别车牌的一张图：不管是从剪贴板粘贴的还是从相册里选的，都先统一成 JPEG。
/// 服务器只认 JPEG、PNG、WebP、BMP、GIF，相册里的 HEIC 它读不出来；手机拍的原图动辄上千万像素，也没有必要整张传上去。
public struct PlateImage: Sendable, Equatable, Transferable {
    public let data: Data
    public let contentType: String

    /// maxSide 是缩放之后最长边的像素数：车牌在画面里只占一小块，2048 足够 OCR 读清，又不会传一张几十 MB 的图。
    static let maxSide = 2048
    static let quality = 0.9

    public init(data: Data, contentType: String) {
        self.data = data
        self.contentType = contentType
    }

    /// Unreadable 是这份数据不是一张读得出来的图片。
    public struct Unreadable: Error, Equatable, Sendable {}

    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { raw in try prepare(raw) }
    }

    /// prepare 把任意格式的图缩到最长边不超过 `maxSide`（小图不放大）、按照片自带的方向摆正，编码成 JPEG。
    /// 解码和编码都重，调用方在主线程之外调它（`Transferable` 的导入本来就在后台）。
    public static func prepare(_ raw: Data) throws -> PlateImage {
        guard let source = CGImageSourceCreateWithData(raw as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0
        else { throw Unreadable() }
        // 按原图的大小定上限：只给一个固定的上限，系统会把小图也放大到它。
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxSide, max(width, height)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Unreadable()
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw Unreadable() }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Unreadable() }
        return PlateImage(data: output as Data, contentType: "image/jpeg")
    }
}
