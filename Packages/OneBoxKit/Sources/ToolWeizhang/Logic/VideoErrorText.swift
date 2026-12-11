import AVFoundation
import Foundation

/// VideoErrorText 把读视频时系统给的错误翻成用户看得懂的话，对应 Web `frame.ts` 的 `describeVideoError`：
/// 一句基础说明，后面带上系统错误码。手机上没有控制台，靠它才能分清「格式不支持」和「解码失败」。
enum VideoErrorText {
    /// 这两组的处理办法不同（换编码、换文件），值得写出原因；其余只留错误码。
    private static let unsupported: Set<Int> = [
        AVError.Code.fileFormatNotRecognized.rawValue, AVError.Code.decoderNotFound.rawValue,
        AVError.Code.operationNotSupportedForAsset.rawValue,
    ]
    private static let damaged: Set<Int> = [
        AVError.Code.decodeFailed.rawValue, AVError.Code.fileFailedToParse.rawValue,
        AVError.Code.invalidSourceMedia.rawValue,
    ]
    private static let protected: Set<Int> = [
        AVError.Code.contentIsProtected.rawValue, AVError.Code.contentIsNotAuthorized.rawValue,
    ]

    /// describe 说这个视频为什么读不了；没有具体的错误（比如系统只说文件不可读）时只有基础说明。
    static func describe(_ error: (any Error)?) -> String {
        guard let error else { return WeizhangMessages.videoUnreadable }
        let nsError = error as NSError
        let code = nsError.code
        // 别的域（比如文件读不了）的错误码与 AVFoundation 的会重名，要带上域名才分得清。
        let label = nsError.domain == AVFoundationErrorDomain ? "\(code)" : "\(nsError.domain) \(code)"
        let reason = reason(domain: nsError.domain, code: code)
        let detail = reason.map { "：\($0)" } ?? ""
        return WeizhangMessages.videoUnreadable + WeizhangMessages.videoErrorCode(label + detail)
    }

    private static func reason(domain: String, code: Int) -> String? {
        guard domain == AVFoundationErrorDomain else { return nil }
        if unsupported.contains(code) { return WeizhangMessages.videoUnsupported }
        if damaged.contains(code) { return WeizhangMessages.videoDamaged }
        if protected.contains(code) { return WeizhangMessages.videoProtected }
        return nil
    }
}
