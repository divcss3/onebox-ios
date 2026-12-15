import OneBoxCore
import Testing

@testable import ToolSystem

struct SettingErrorsTests {
    @Test("按 label 前缀把错误归到字段")
    func mapsMessageToField() {
        let settings = [apiKey, model]
        let message = "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文"
        #expect(SettingErrors.fieldKey(for: message, settings: settings) == "deepseek.api_key")
    }

    @Test("拆成字段错误或组级错误")
    func split() {
        let split = SettingErrors.splitSaveFailure(
            ApiError(status: 400, message: "模型 不能为空"), settings: [model])
        #expect(split.fieldErrors["deepseek.model"] == "模型 不能为空")
        #expect(split.groupError.isEmpty)
    }
}
