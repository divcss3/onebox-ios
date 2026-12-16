import Testing

@testable import ToolPlaces

struct MockRandomTests {
    @Test("同一个种子永远给出同一串数，不同的种子不一样")
    func deterministic() {
        var first = MockRandom("a", "1")
        var second = MockRandom("a", "1")
        var other = MockRandom("a", "2")
        let firstValues = (0..<5).map { _ in first.next() }
        #expect(firstValues == (0..<5).map { _ in second.next() })
        #expect(firstValues != (0..<5).map { _ in other.next() })
    }

    @Test("区间取值不越界，边界都能取到")
    func ranges() {
        var rng = MockRandom(seed: 7)
        let ints = (0..<2000).map { _ in rng.int(in: 3...6) }
        #expect(ints.allSatisfy { (3...6).contains($0) })
        #expect(Set(ints) == [3, 4, 5, 6])
        let units = (0..<2000).map { _ in rng.unit() }
        #expect(units.allSatisfy { $0 >= 0 && $0 < 1 })
    }

    @Test("字符串种子固定：不依赖每次启动都换盐的 Hasher")
    func stableSeed() {
        var rng = MockRandom("fenghuang-yinghui", "0")
        var same = MockRandom("fenghuang-yinghui", "0")
        #expect(rng.next() == same.next())
        // 拼接的边界要算数：("ab", "c") 与 ("a", "bc") 不是同一个种子。
        var left = MockRandom("ab", "c")
        var right = MockRandom("a", "bc")
        #expect(left.next() != right.next())
    }
}
