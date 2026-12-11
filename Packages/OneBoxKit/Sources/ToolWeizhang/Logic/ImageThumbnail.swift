import ImageIO
import UIKit

/// ImageThumbnail 把一张大图缩成屏幕用得上的位图。行车记录仪的画面是 4K 的，直接交给 `Image` 会整张解成几十 MB 的位图，
/// 三张截图加一个放大的就能把内存撑起来；缩略图只有几百 KB。
enum ImageThumbnail {
    /// make 缩成最长边 `maxPixel` 像素的图，按图自带的方向摆正；读不出来是 nil。解码很重，要离开主线程。
    @concurrent
    static func make(from data: Data, maxPixel: Int) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
