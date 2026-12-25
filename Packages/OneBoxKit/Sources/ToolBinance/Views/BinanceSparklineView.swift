import OneBoxDesign
import SwiftUI

/// BinanceSparklineView 是交易对卡片上的小折线图：折线、线下渐变与虚线基准。
/// 美股合约在标的交易时段内从开盘画到此刻；标的休市（NO_TRADING）时和其他合约一样按近 24 小时画。
/// 不画蜡烛，也不接手势：整张卡片仍是下单弹层的入口，最新价的跳动由调用方重画。
/// 平仓偏移不占卡片上的位置，读屏软件通过这个小图的无障碍标签读它。
struct BinanceSparklineView: View {
    let points: [Double]
    let timedPoints: [BinanceSpark.TimedPoint]?
    let session: BinanceMarketSession?
    let baseline: Double?
    let tone: Color
    let accessibilityLabel: String
    let identifier: String

    init(
        points: [Double], timedPoints: [BinanceSpark.TimedPoint]? = nil, session: BinanceMarketSession? = nil,
        baseline: Double?, tone: Color, accessibilityLabel: String, identifier: String
    ) {
        self.points = points
        self.timedPoints = timedPoints
        self.session = session
        self.baseline = baseline
        self.tone = tone
        self.accessibilityLabel = accessibilityLabel
        self.identifier = identifier
    }

    private var geometry: BinanceSparkGeometry? {
        if let timedPoints, let session {
            return BinanceSparkGeometry.make(sessionPoints: timedPoints, baseline: baseline, session: session)
        }
        return BinanceSparkGeometry.make(points: points, baseline: baseline)
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0, let chart = geometry else { return }
            let mapped = chart.points.map {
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
            if let baselineY = chart.baselineY {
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
