import Foundation
import Testing

@testable import OneBoxDesign

/// 图表的纯逻辑：刻度上的数字、纵轴的上限与间隔、叠加时的峰值。画出来的样子靠界面测试与截图看。
struct ChartTypesTests {
    // MARK: trimTick（逐条对应 Web 的 `axis.test.ts`）

    @Test(
        "刻度上没有信息的零要去掉",
        arguments: [
            ("100.0%", "100%"), ("0.0%", "0%"), ("200.0 KB/s", "200 KB/s"), ("1000.0 KB/s", "1000 KB/s"),
            ("1.0 GB/s", "1 GB/s"), ("20.00", "20"), ("0.00", "0"),
        ])
    func trimTickDropsZeros(label: String, expected: String) {
        #expect(ChartLabels.trimTick(label) == expected)
    }

    @Test("有信息的那一位要留着", arguments: [("2.50", "2.5"), ("1.50 MB/s", "1.5 MB/s")])
    func trimTickKeepsTheDigitThatCounts(label: String, expected: String) {
        #expect(ChartLabels.trimTick(label) == expected)
    }

    @Test("原样不动的写法", arguments: ["195.3 KB/s", "10.05", "100", "0 B/s", "—", "", "1.5.0"])
    func trimTickLeavesTheRest(label: String) {
        #expect(ChartLabels.trimTick(label) == label)
    }

    @Test("一句话里有几个数就各自去零；只认 ASCII 数字")
    func trimTickHandlesEveryNumber() {
        #expect(ChartLabels.trimTick("1.0 – 2.50") == "1 – 2.5")
        #expect(ChartLabels.trimTick("3.0.0") == "3.0")
        // 全角数字不是 Web 里 `\d` 认的数字，不动它。
        #expect(ChartLabels.trimTick("１．００") == "１．００")
    }

    // MARK: 纵轴

    @Test("固定上限的轴把刻度均分成四格")
    func fixedAxis() {
        let axis = ChartAxis.fixed(max: 100)
        #expect(axis.max == 100)
        #expect(axis.step == 25)
        #expect(axis.ticks == [0, 25, 50, 75, 100])
        #expect(axis.label == nil)
    }

    @Test("自动轴取 1、2、2.5、5 的十的整数倍，让峰值不超过四格")
    func automaticAxis() {
        let cases: [(peak: Double, max: Double, step: Double)] = [
            (2.29, 3, 1), (0.61, 0.8, 0.2), (0.05, 0.06, 0.02), (17, 20, 5), (95, 100, 25),
            (1, 1, 0.25), (3.2, 4, 1), (4_000, 4_000, 1_000), (4_100, 6_000, 2_000),
        ]
        for item in cases {
            let axis = ChartAxis.automatic(peak: item.peak)
            #expect(axis.max >= item.peak, "峰值 \(item.peak)")
            #expect(abs(axis.max - item.max) < item.max * 1e-9, "峰值 \(item.peak) 的轴顶是 \(axis.max)")
            #expect(abs(axis.step - item.step) < item.step * 1e-9, "峰值 \(item.peak) 的间隔是 \(axis.step)")
        }
    }

    @Test("自动轴在整个量级上都装得下峰值，且不超过四格")
    func automaticAxisAlwaysFits() {
        var peak = 1e-3
        while peak < 1e9 {
            let axis = ChartAxis.automatic(peak: peak)
            let steps = (axis.max / axis.step).rounded()
            #expect(axis.max >= peak * (1 - 1e-12), "峰值 \(peak)")
            #expect(steps <= 4, "峰值 \(peak)")
            #expect(steps >= 1, "峰值 \(peak)")
            peak *= 1.31
        }
    }

    @Test("没有数据、全是零或不是数时用 emptyTop 当峰值", arguments: [0.0, -3, Double.nan, .infinity])
    func automaticAxisWithoutData(peak: Double) {
        let axis = ChartAxis.automatic(peak: peak)
        #expect(axis.max == 1)
        #expect(axis.step == 0.25)
        #expect(ChartAxis.automatic(peak: peak, emptyTop: 4).max == 4)
    }

    @Test("刻度列表从 0 走到轴顶；间隔不合理时只有两端")
    func ticks() {
        #expect(ChartAxis(max: 3, step: 1).ticks == [0, 1, 2, 3])
        #expect(ChartAxis(max: 10, step: 0).ticks == [0, 10])
        #expect(ChartAxis(max: 10, step: -1).ticks == [0, 10])
        #expect(ChartAxis(max: 1e9, step: 1).ticks == [0, 1e9])
    }

    // MARK: 叠加的峰值（逐条对应 Web 的 `peakOf`）

    private func series(_ values: [Double?]...) -> [ChartSeries] {
        values.enumerated().map { index, values in
            ChartSeries(id: "s\(index)", label: "s\(index)", color: .accent, values: values)
        }
    }

    @Test("不叠加时是单条曲线的最大值")
    func peakWithoutStacking() {
        #expect(ChartSeries.peak(of: series([1, 5, nil], [2, 3, 4]), stacked: false) == 5)
    }

    @Test("叠加时是各条曲线逐格相加的和，缺读数的格子不占高度")
    func peakWhenStacked() {
        #expect(ChartSeries.peak(of: series([1, 5, nil], [2, 3, 4]), stacked: true) == 8)
        #expect(ChartSeries.peak(of: series([nil, nil], [nil, nil]), stacked: true) == 0)
    }

    @Test("各条曲线长短不一也不出错；没有曲线时峰值是零")
    func peakWithRaggedOrNoSeries() {
        #expect(ChartSeries.peak(of: series([1], [1, 2, 9]), stacked: true) == 9)
        #expect(ChartSeries.peak(of: [], stacked: true) == 0)
        #expect(ChartSeries.peak(of: [], stacked: false) == 0)
    }
}
