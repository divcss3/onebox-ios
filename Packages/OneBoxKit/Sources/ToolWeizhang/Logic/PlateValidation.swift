import Foundation

/// PlateValidation 校验中国大陆民用车牌形状，规则与后端 `plate.go`、Web `plate.ts` 一致。
public enum PlateValidation {
    public static let errorMessage = "请填写正确的车牌号，如：粤B12345"

    private static let provinces = "京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼使领"
    private static let specialSuffix = "挂学警港澳使领"
    public static let defaultPrefix = "粤B"

    /// normalize 整理输入：大写并去掉空白与「@」。
    public static func normalize(_ raw: String) -> String {
        raw.uppercased().filter { char in
            !char.isWhitespace && char != "@"
        }
    }

    /// validate 合格时返回整理后的车牌，否则返回 nil。
    public static func validate(_ raw: String) -> String? {
        let plate = normalize(raw)
        guard !plate.isEmpty, plate != defaultPrefix else { return nil }
        let chars = Array(plate)
        guard chars.count == 7 || chars.count == 8 else { return nil }
        guard provinces.contains(chars[0]) else { return nil }
        guard isOfficeLetter(chars[1]) else { return nil }
        for ch in chars.dropFirst(2) {
            guard isBodyCharacter(ch) else { return nil }
        }
        if chars.count == 8, isDigit(chars[2]) { return nil }
        return plate
    }

    /// isDigit 只认 0–9：`Character.isNumber` 连全角数字、上标和汉字数字也认，车牌里不能有。
    private static func isDigit(_ char: Character) -> Bool {
        guard let scalar = char.unicodeScalars.first, char.unicodeScalars.count == 1 else { return false }
        return scalar.value >= 48 && scalar.value <= 57
    }

    private static func isOfficeLetter(_ char: Character) -> Bool {
        guard let scalar = char.unicodeScalars.first, char.unicodeScalars.count == 1 else { return false }
        guard scalar.value >= 65, scalar.value <= 90 else { return false }
        return char != "I" && char != "O"
    }

    private static func isBodyCharacter(_ char: Character) -> Bool {
        if isDigit(char) { return true }
        if isOfficeLetter(char) { return true }
        return specialSuffix.contains(char)
    }
}
