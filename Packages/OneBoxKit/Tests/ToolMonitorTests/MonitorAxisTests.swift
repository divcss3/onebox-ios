import Foundation
import OneBoxDesign
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `axis.test.ts`（速率轴）。
struct MonitorAxisTests {
    private let kb = 1024.0
    private let mb = 1024.0 * 1024
    private let gb = 1024.0 * 1024 * 1024

    /// 一根轴上从 0 到轴顶的所有刻度，按轴自己的写法。
    private func ticks(_ peak: Double) -> [String] {
        let axis = ByteAxis.axis(peak: peak)
        return axis.ticks.map { axis.label?($0) ?? "" }
    }

    @Test("轴顶是装得下峰值的整数个整齐的间隔")
    func topsOutAtAWholeNumberOfRoundSteps() {
        #expect(ByteAxis.axis(peak: 800_000).step == 200 * kb)
        #expect(ByteAxis.axis(peak: 800_000).max == 800 * kb)
        #expect(ByteAxis.axis(peak: 183.4 * kb).step == 50 * kb)
        #expect(ByteAxis.axis(peak: 183.4 * kb).max == 200 * kb)
        #expect(ByteAxis.axis(peak: 286.1 * mb).step == 100 * mb)
        #expect(ByteAxis.axis(peak: 286.1 * mb).max == 300 * mb)
    }

    @Test("峰值恰好落在第五格上时用五格，不多开第六格")
    func fiveStepsRatherThanASixth() {
        #expect(ByteAxis.axis(peak: 5 * kb).step == kb)
        #expect(ByteAxis.axis(peak: 5 * kb).max == 5 * kb)
        #expect(ByteAxis.axis(peak: 100 * mb).step == 20 * mb)
        #expect(ByteAxis.axis(peak: 100 * mb).max == 100 * mb)
    }

    @Test("换到下一个单位，而不是用上一个单位数到几千")
    func movesUpToTheNextUnit() {
        #expect(ByteAxis.axis(peak: 3 * mb).step == mb)
        #expect(ByteAxis.axis(peak: 3 * mb).max == 3 * mb)
        #expect(ByteAxis.axis(peak: 1.2 * gb).step == 500 * mb)
        #expect(ByteAxis.axis(peak: 1.2 * gb).max == 1500 * mb)
        #expect(ByteAxis.axis(peak: 3 * gb).step == gb)
        #expect(ByteAxis.axis(peak: 3 * gb).max == 3 * gb)
    }

    @Test("至少到 4 KB/s：空闲时几个字节的抖动不该撑满一整张图")
    func neverBelowFourKilobytes() {
        for peak in [0.0, 37] {
            #expect(ByteAxis.axis(peak: peak).step == kb)
            #expect(ByteAxis.axis(peak: peak).max == 4 * kb)
        }
    }

    @Test("不是数、无穷大、负数都当没有流量", arguments: [Double.nan, .infinity, -5])
    func treatsNonsenseAsNoTraffic(peak: Double) {
        #expect(ByteAxis.axis(peak: peak).step == kb)
        #expect(ByteAxis.axis(peak: peak).max == 4 * kb)
    }

    @Test("峰值总在轴顶之下，轴上有三到五格")
    func leavesThePeakUnderTheTop() {
        var peak = 1.0
        while peak < 1e13 {
            let axis = ByteAxis.axis(peak: peak)
            let steps = axis.max / axis.step
            #expect(axis.max >= peak, "peak \(peak)")
            #expect(steps == steps.rounded(), "peak \(peak)")
            #expect(steps >= 3, "peak \(peak)")
            #expect(steps <= 5, "peak \(peak)")
            peak *= 1.37
        }
    }

    @Test("刻度读作整齐的数字")
    func ticksReadAsRoundNumbers() {
        #expect(ticks(800_000) == ["0", "200 KB/s", "400 KB/s", "600 KB/s", "800 KB/s"])
        #expect(ticks(286.1 * mb) == ["0", "100 MB/s", "200 MB/s", "300 MB/s"])
        #expect(ticks(0) == ["0", "1 KB/s", "2 KB/s", "3 KB/s", "4 KB/s"])
    }

    @Test("每个刻度都写成同一个单位，即使自动挑的单位在这里会换")
    func everyTickUsesTheSameUnit() {
        // 1500 KB 自己挑单位会写成 "1.5 MB/s"，和 "1000 KB/s" 在同一根轴上混用两个单位，而且 1.5 并不精确。
        #expect(ticks(1100 * kb) == ["0", "500 KB/s", "1000 KB/s", "1500 KB/s"])
        #expect(ticks(1.2 * gb) == ["0", "500 MB/s", "1000 MB/s", "1500 MB/s"])
    }

    @Test("不论峰值多少，每个刻度都是某个单位的整数倍，且同一根轴只有一个单位")
    func everyTickIsAWholeNumberOfOneUnit() {
        var peak = 1.0
        while peak < 1e13 {
            let labels = ticks(peak)
            let why = "peak \(peak): \(labels.joined(separator: ", "))"
            #expect(labels.first == "0", "\(why)")
            let units = Set(labels.dropFirst().compactMap { $0.split(separator: " ").last })
            #expect(units.count == 1, "\(why)")
            #expect(
                labels.dropFirst().allSatisfy { label in
                    label.wholeMatch(of: #/\d+ [KMGT]B\/s/#) != nil
                }, "\(why)")
            peak *= 1.37
        }
    }

    @Test("没有哪台机器会出现的峰值退回均分，不带自己的刻度写法")
    func fallsBackToAnEvenSplit() {
        let axis = ByteAxis.axis(peak: 1e18)
        #expect(axis.label == nil)
        #expect(axis.max == 1e18)
        #expect(axis.step == 1e18 / 5)
    }
}
