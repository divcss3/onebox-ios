import OneBoxDesign
import SwiftUI

/// BinanceSparklineView 是交易对卡片上的近 24 小时折线小图：折线、线下渐变与 24 小时前价格的虚线基准。
/// 不画蜡烛，也不接手势：整张卡片仍是下单弹层的入口，最新价的跳动由调用方重画。
/// 平仓偏移不占卡片上的位置，读屏软件通过这个小图的无障碍标签读它。
struct BinanceSparklineView: View {
    let points: [Double]
    let baseline: Double?
    let tone: Color
    let accessibilityLabel: String
    let identifier: String

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0,
                let geometry = BinanceSparkGeometry.make(points: points, baseline: baseline)
            else { return }
            let mapped = geometry.points.map {
                CGPoint(x: CGFloat($0.x) * size.width, y: CGFloat($0.y) * size.height)
            }
            var line = Path()
            if let first = mapped.first {
                line.move(to: first)
                for point in mapped.dropFirst() { line.addLine(to: point) }
            }
            var area = line
            if let first = mapped.first, let last = mapped.last {
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
            }
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [tone.opacity(0.22), tone.opacity(0)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            if let baselineY = geometry.baselineY {
                var dashed = Path()
                let y = CGFloat(baselineY) * size.height
                dashed.move(to: CGPoint(x: 0, y: y))
                dashed.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(
                    dashed, with: .color(Token.shade.opacity(0.25)),
                    style: StrokeStyle(lineWidth: 1, dash: [2.5, 2.5]))
            }
            context.stroke(
                line, with: .color(tone),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }
}
