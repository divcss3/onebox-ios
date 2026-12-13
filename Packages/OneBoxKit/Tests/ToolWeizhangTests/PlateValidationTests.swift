import Foundation
import Testing

@testable import ToolWeizhang

struct PlateValidationTests {
    private struct Vectors: Decodable {
        let message: String
        let valid: [ValidCase]
        let invalid: [String]

        struct ValidCase: Decodable {
            let input: String
            let out: String

            enum CodingKeys: String, CodingKey {
                case input = "in"
                case out
            }
        }
    }

    /// vectorsURL 从本文件往上找后端的向量文件；只有完整的 onebox 仓库里才有它，同步到公开仓库的 iOS 源码里没有后端目录。
    static func vectorsURL() -> URL? {
        let relative = "backend/internal/modules/weizhang/testdata/plate-vectors.json"
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while dir.path != "/" {
            let candidate = dir.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            dir.deleteLastPathComponent()
        }
        return nil
    }

    @Test(
        "车牌向量：提示与后端、Web 一致",
        .enabled(if: PlateValidationTests.vectorsURL() != nil, "只有完整的 onebox 仓库里才有后端的向量文件"))
    func vectorsMatch() throws {
        let url = try #require(Self.vectorsURL())
        let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
        #expect(vectors.message == PlateValidation.errorMessage)
        for item in vectors.valid {
            #expect(PlateValidation.validate(item.input) == item.out, "「\(item.input)」应当整理成「\(item.out)」")
        }
        for item in vectors.invalid {
            #expect(PlateValidation.validate(item) == nil, "「\(item)」应当不合格")
        }
    }

    @Test("全角数字、汉字数字不算车牌里的数字")
    func rejectsNonAsciiDigits() {
        #expect(PlateValidation.validate("粤B１２３４５") == nil)
        #expect(PlateValidation.validate("粤B一二三四五") == nil)
        #expect(PlateValidation.validate("粤B12345") == "粤B12345")
    }

    @Test("只有默认的「粤B」或空白不算填了车牌")
    func rejectsTheDefaultPrefixAndBlank() {
        #expect(PlateValidation.validate("粤B") == nil)
        #expect(PlateValidation.validate("  ") == nil)
        #expect(PlateValidation.validate(" 粤b ") == nil)
    }
}
