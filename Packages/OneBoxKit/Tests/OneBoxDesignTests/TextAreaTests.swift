import SwiftUI
import Testing

@testable import OneBoxDesign

/// 单行文字框（地址）里的换行怎么处理，对应 Web `AppleTextarea` 的 `flatten`：连续的几处换行算一处，变成一个空格。
@MainActor
struct TextAreaTests {
    @Test(
        "换行变成空格；连续的几处（含 CRLF）只算一处",
        arguments: [
            ("示例大道\n示例路", "示例大道 示例路"),
            ("示例大道\r\n示例路", "示例大道 示例路"),
            ("示例大道\r示例路", "示例大道 示例路"),
            ("示例大道\n\n\n示例路", "示例大道 示例路"),
            ("示例大道\n \n示例路", "示例大道   示例路"),
            ("\n示例大道\n", " 示例大道 "),
            ("示例大道", "示例大道"),
            ("", ""),
        ])
    func flattensLineBreaks(input: String, expected: String) {
        #expect(OneBoxTextArea<EmptyView>.flatten(input) == expected)
    }
}
