import Foundation
import Testing

@testable import ToolFund

/// 向量抄自 Web 的 `etfSort.test.ts`。
struct FundEtfSortTests {
    private let items = [
        etfItem(code: "A", growth: 9, premium: 12, real: -3, totalFee: 0.6),
        etfItem(code: "B", growth: 8, premium: 9, real: -1, totalFee: 0.6),
        etfItem(code: "C", growth: 10, premium: 12, real: -2, totalFee: 0.3),
        etfBlank(code: "D"),
    ]

    private func codes(_ key: EtfSortKey, _ list: [EtfItem]? = nil) -> String {
        key.sorted(list ?? items).map(\.code).joined()
    }

    @Test("含金量与增长从高到低，溢价与费率从低到高")
    func directions() {
        #expect(codes(.real) == "BCAD")
        #expect(codes(.growth) == "CABD")
        #expect(codes(.premium) == "BACD")
        #expect(codes(.fee) == "CABD")
    }

    @Test("每个排序键只看自己的那一项：四项的名次两两不同，读错字段就排错")
    func eachKeyReadsItsOwnField() {
        let list = [
            etfItem(code: "A", growth: 1, premium: 1, real: 1, totalFee: 1),
            etfItem(code: "B", growth: 2, premium: 3, real: 2, totalFee: 3),
            etfItem(code: "C", growth: 4, premium: 2, real: 3, totalFee: 4),
            etfItem(code: "D", growth: 3, premium: 4, real: 4, totalFee: 2),
        ]
        #expect(codes(.real, list) == "DCBA")
        #expect(codes(.growth, list) == "CDBA")
        #expect(codes(.premium, list) == "ACBD")
        #expect(codes(.fee, list) == "ADBC")
    }

    @Test("缺数据的始终排在最后，数值相同时保持原有顺序")
    func missingLastAndStableTies() {
        // 溢价 A、C 相同，保持 A 在 C 前；D 没有数据在最后。
        #expect(codes(.premium) == "BACD")
        // 费率 A、B 相同，保持 A 在 B 前。
        #expect(codes(.fee) == "CABD")
    }

    @Test("缺的只是排序用的那一项：别的项缺不影响它排在哪")
    func onlyTheSortedFieldMatters() {
        let list = [
            etfItem(code: "A", growth: nil, real: 3),
            etfItem(code: "B", growth: 5, real: nil),
        ]
        #expect(codes(.growth, list) == "BA")
        #expect(codes(.real, list) == "AB")
    }

    @Test("都缺数据时保持原有顺序；空名单还是空的")
    func degenerateInputs() {
        let blanks = ["X", "Y", "Z"].map { etfBlank(code: $0) }
        for key in EtfSortKey.allCases {
            #expect(codes(key, blanks) == "XYZ")
            #expect(codes(key, []) == "")
        }
    }

    @Test("缺数据的几只之间保持原有顺序，也在有数据的后面")
    func severalMissingKeepTheirOrder() {
        let list = [etfBlank(code: "X"), etfItem(code: "A", real: 1), etfBlank(code: "Y"), etfItem(code: "B", real: 2)]
        #expect(codes(.real, list) == "BAXY")
    }

    @Test("零是有数据：排在负数前面，不当成缺的")
    func zeroIsAFigure() {
        let list = [etfItem(code: "A", real: -1), etfItem(code: "B", real: 0), etfBlank(code: "C")]
        #expect(codes(.real, list) == "BAC")
        #expect(codes(.fee, [etfItem(code: "A", totalFee: 0.6), etfItem(code: "B", totalFee: 0)]) == "BA")
    }

    @Test("不改动传入的数组")
    func doesNotMutate() {
        let before = items.map(\.code).joined()
        _ = EtfSortKey.real.sorted(items)
        #expect(items.map(\.code).joined() == before)
    }

    @Test("四种排序的名字与顺序：含金量、增长、溢价、费率，默认第一个")
    func titles() {
        #expect(EtfSortKey.allCases.map(\.title) == ["含金量", "增长", "溢价", "费率"])
        #expect(EtfSortKey.allCases.first == .real)
    }
}
