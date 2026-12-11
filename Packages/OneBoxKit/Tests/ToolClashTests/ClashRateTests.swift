import Testing

@testable import ToolClash

/// 速率的算法，逐条对应 Web 的 `traffic.test.ts`。
struct ClashRateTests {
    private func sample(_ at: Int64, _ upload: Int64, _ download: Int64) -> ClashTraffic {
        ClashTraffic(uploadTotal: upload, downloadTotal: download, connections: 3, at: at)
    }

    @Test("速率是两次读数之间移动的量除以相隔的秒数")
    func dividesWhatMovedByTheSeconds() {
        let rate = ClashRate.between(sample(10_000, 1_000, 5_000), sample(12_000, 3_000, 11_000))
        #expect(rate == ClashRate(up: 1_000, down: 3_000))
    }

    @Test("第一次读数算不出速率")
    func noRateFromTheFirstReading() {
        #expect(ClashRate.between(nil, sample(10_000, 1_000, 5_000)) == nil)
    }

    @Test("什么都没动是 0，不是没有")
    func zeroIsNotMissing() {
        let rate = ClashRate.between(sample(10_000, 1_000, 5_000), sample(13_000, 1_000, 5_000))
        #expect(rate == ClashRate(up: 0, down: 0))
    }

    @Test("两次读数的时刻相同或倒退，除出来是无穷大或负数，算不了", arguments: [10_000, 9_000] as [Int64])
    func cannotTellFromTheSameOrAnEarlierInstant(at: Int64) {
        #expect(ClashRate.between(sample(10_000, 1_000, 5_000), sample(at, 2_000, 6_000)) == nil)
    }

    @Test("内核重启后累计值从头数起、差是负的：那一次不算，下一次就恢复")
    func skipsTheReadingAfterAKernelRestart() {
        let before = sample(10_000, 9_000, 9_000)
        #expect(ClashRate.between(before, sample(12_000, 100, 100)) == nil)
        #expect(ClashRate.between(before, sample(12_000, 100, 90_000)) == nil)
        #expect(ClashRate.between(before, sample(12_000, 90_000, 100)) == nil)
        let after = sample(12_000, 100, 100)
        #expect(ClashRate.between(after, sample(14_000, 2_148, 4_196)) == ClashRate(up: 1_024, down: 2_048))
    }
}
