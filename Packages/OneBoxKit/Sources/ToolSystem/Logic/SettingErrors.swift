import Foundation
import OneBoxCore

/// SettingErrors 把保存失败时服务端的中文原因落到对应字段，与 Web `settingErrors.ts` 一致。
public enum SettingErrors {
    /// fieldKey 在设置项里找消息开头最长的 label，作为出错字段的键。
    public static func fieldKey(for message: String, settings: [SettingItem]) -> String? {
        var best: (key: String, length: Int)?
        for setting in settings {
            guard message.hasPrefix(setting.label) else { continue }
            if best == nil || setting.label.count > best!.length {
                best = (setting.key, setting.label.count)
            }
        }
        return best?.key
    }

    public struct Split: Equatable, Sendable {
        public var fieldErrors: [String: String]
        public var groupError: String
    }

    /// splitSaveFailure 把一次保存失败拆成字段级与组级错误。
    public static func splitSaveFailure(_ error: any Error, settings: [SettingItem]) -> Split {
        guard let apiError = error as? ApiError else {
            return Split(fieldErrors: [:], groupError: "出错了，请稍后重试")
        }
        if let key = fieldKey(for: apiError.message, settings: settings) {
            return Split(fieldErrors: [key: apiError.message], groupError: "")
        }
        return Split(fieldErrors: [:], groupError: apiError.message)
    }
}
