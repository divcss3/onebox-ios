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

    private func loadVectors() throws -> Vectors {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("backend/internal/modules/weizhang/testdata/plate-vectors.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Vectors.self, from: data)
    }

    @Test("车牌向量：提示与后端、Web 一致")
    func vectorsMatch() throws {
        let vectors = try loadVectors()
        #expect(vectors.message == PlateValidation.errorMessage)
        for item in vectors.valid {
            #expect(PlateValidation.validate(item.input) == item.out)
        }
        for item in vectors.invalid {
            #expect(PlateValidation.validate(item) == nil)
        }
    }
}
