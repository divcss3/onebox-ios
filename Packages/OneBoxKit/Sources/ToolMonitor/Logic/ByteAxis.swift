import Foundation
import OneBoxDesign

/// ByteAxis 是速率图（字节/秒）的纵轴：刻度落在 1024 进制的整齐数字上，逐条对应 Web 的 `axis.ts`。
public enum ByteAxis {
    /// 刻度只用 KB 起的单位：空闲时的几个字节不该撑出一根轴。
    private static let units: [(size: Double, name: String)] = [
        (1024, "KB"), (1024 * 1024, "MB"), (1024 * 1024 * 1024, "GB"), (1024 * 1024 * 1024 * 1024, "TB"),
    ]
    /// 每个单位里只取 1、2、5 的十的整数倍，刻度才读作「200 KB/s」，而不是「195.3 KB/s」。
    /// 下一个单位的 1 比上一个单位的 500 大，所以逐单位排下去，间隔是单调变大的。
    private static let mantissas: [Double] = [1, 2, 5, 10, 20, 50, 100, 200, 500]
    private static let maxSteps = 5.0
    /// 空闲时几个字节的抖动不该撑满一整张图，所以轴至少到 4 KB/s。
    private static let minimumTop = 4.0 * 1024

    /// axis 找最小的「整齐」间隔，让峰值不超过五格，上限是装得下峰值的整数格。
    /// 刻度由这里统一写成同一个单位的整数（「0、200 KB/s、400 KB/s」）：让系统自己挑单位，
    /// 1500 KB 会写成「1.5 MB/s」，和同一根轴上的「1000 KB/s」混着用两个单位，而且 1.5 并不精确。
    public static func axis(peak: Double) -> ChartAxis {
        let top = Swift.max(peak.isFinite ? peak : 0, minimumTop)
        for unit in units {
            for mantissa in mantissas {
                let step = mantissa * unit.size
                let steps = (top / step).rounded(.up)
                if steps <= maxSteps {
                    let size = unit.size
                    let name = unit.name
                    return ChartAxis(max: steps * step, step: step) { value in
                        value == 0 ? "0" : "\(wholeOrTenths(value / size)) \(name)/s"
                    }
                }
            }
        }
        // 超过 2500 TB/s：不是这台机器上会出现的数字，退回均分，刻度沿用图表自己的写法。
        return ChartAxis(max: top, step: top / maxSteps)
    }

    /// 刻度恰是单位的整数倍；取一位小数只是给浮点误差兜底，整数不带小数点，与 JavaScript 里 `Number(x.toFixed(1))` 的写法一致。
    private static func wholeOrTenths(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(rounded)
    }
}
