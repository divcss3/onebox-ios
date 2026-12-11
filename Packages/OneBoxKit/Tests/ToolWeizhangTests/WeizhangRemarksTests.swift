import Foundation
import Testing

@testable import ToolWeizhang

/// 常用备注的内容与 Web 的 `remarkPresets.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 对着源码守着），
/// 这里守的是它们填进补充描述之后上游收得下。
struct WeizhangRemarksTests {
    private var all: [String] { WeizhangRemarks.groups.flatMap(\.items) }

    @Test("常用的在前，其他常见的在后")
    func groupOrder() {
        #expect(
            WeizhangRemarks.groups.map { [$0.title, String($0.items.count)] } == [["常用", "16"], ["其他常见违法代码", "15"]])
    }

    @Test("每条都以违法代码打头，和交警写备注的习惯一样")
    func startsWithTheViolationCode() {
        for remark in all {
            #expect(remark.range(of: #"^\d{4,5}[A-Z]?\S"#, options: .regularExpression) != nil, "\(remark)")
        }
    }

    @Test("没有重复的条目，也没有同一个违法代码用了两次")
    func noRepeats() throws {
        #expect(Set(all).count == all.count)
        var seen: Set<String> = []
        for remark in all {
            let range = try #require(remark.range(of: #"^\d{4,5}[A-Z]?"#, options: .regularExpression))
            #expect(seen.insert(String(remark[range])).inserted, "\(remark)")
        }
    }

    @Test("放得进补充描述：单行、首尾没有空白、不超过上游的字数限制")
    func fitsTheDescriptionBox() {
        #expect(WeizhangRemarks.maxLength == 100)
        for remark in all {
            #expect(remark == remark.trimmingCharacters(in: .whitespacesAndNewlines), "\(remark)")
            #expect(!remark.contains("\n") && !remark.contains("\r"), "\(remark)")
            #expect(remark.count <= WeizhangRemarks.maxLength, "\(remark)")
        }
    }

    @Test("容易写错的几条，措辞保持原样")
    func keepsTheEasyToGetWrongWording() {
        for remark in [
            "81001起步、转弯、变更车道、靠边停车不按规定使用转向灯", "80760主驾抛洒垃圾（时分秒）", "8314D妨碍安全驾驶，如抽烟有位移",
            "86360闯红灯", "1116驾驶机动车违反禁令标志指示（大车右转必停）",
        ] {
            #expect(all.contains(remark), "\(remark)")
        }
    }
}
