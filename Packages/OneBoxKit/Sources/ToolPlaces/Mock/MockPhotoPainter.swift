import CoreGraphics
import UIKit

/// MockPhotoPainter 用 CoreGraphics 把一个 `SceneSpec` 画成一张「照片」：日落、夜景、山、海、美食……
/// 模拟数据不带图片文件、也不走网络，所有画面都是按种子画出来的，同一个种子永远画出同一张，截图才对得上。
/// 它只做纯绘制，没有任何界面状态，可以放心在后台线程调用。
///
/// 画面里的颜色全部用「色相、饱和度、明度」写（`Brush.hsb`），不是界面用的颜色，不走 `Token`：它们是照片里的像素。
enum MockPhotoPainter {
    /// render 画一张宽 `pixelWidth` 像素的图，高度由长宽比决定。
    static func render(_ spec: SceneSpec, pixelWidth: Int) -> UIImage {
        let width = CGFloat(max(16, pixelWidth))
        let size = CGSize(width: width, height: (width / spec.aspect).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            var brush = Brush(ctx: context.cgContext, size: size, rng: MockRandom(seed: spec.seed))
            switch spec.kind {
            case .sunset: brush.paintSunset()
            case .skyline: brush.paintSkyline()
            case .nightLights: brush.paintNightLights()
            case .mountains: brush.paintMountains()
            case .forest: brush.paintForest()
            case .food: brush.paintFood()
            case .flowers: brush.paintFlowers()
            case .sea: brush.paintSea()
            case .cafe: brush.paintCafe()
            case .street: brush.paintStreet()
            }
            brush.finish()
        }
    }
}

/// Brush 是画笔：包着绘图上下文、画布大小与随机数，提供渐变、柔光、起伏的山脊这几样画景用得到的基本动作。
struct Brush {
    let ctx: CGContext
    let size: CGSize
    var rng: MockRandom

    var w: CGFloat { size.width }
    var h: CGFloat { size.height }

    /// r 在范围里取一个 CGFloat：画图量的是几何长度，与 `rng.value(in:)` 的 Double 分开，免得类型推断来回猜。
    mutating func r(_ range: ClosedRange<CGFloat>) -> CGFloat {
        CGFloat(rng.value(in: Double(range.lowerBound)...Double(range.upperBound)))
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// hsb 用色相、饱和度、明度（都在 0…1）造一个颜色。
    static func hsb(_ hue: Double, _ saturation: Double, _ brightness: Double, _ alpha: Double = 1) -> CGColor {
        let scaled = (hue - hue.rounded(.down)) * 6
        let sector = Int(scaled)
        let fraction = scaled - Double(sector)
        let p = brightness * (1 - saturation)
        let q = brightness * (1 - saturation * fraction)
        let t = brightness * (1 - saturation * (1 - fraction))
        let (red, green, blue): (Double, Double, Double) =
            switch sector % 6 {
            case 0: (brightness, t, p)
            case 1: (q, brightness, p)
            case 2: (p, brightness, t)
            case 3: (p, q, brightness)
            case 4: (t, p, brightness)
            default: (brightness, p, q)
            }
        return CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    /// faded 是同一个颜色完全透明的版本：渐变的另一头用它，才不会在中间带出一圈发灰的边。
    static func faded(_ color: CGColor, to alpha: CGFloat = 0) -> CGColor {
        color.copy(alpha: alpha) ?? color
    }

    private func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient? {
        CGGradient(
            colorsSpace: Self.space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))
    }

    // MARK: 填充

    func fill(_ color: CGColor, _ rect: CGRect? = nil) {
        ctx.setFillColor(color)
        ctx.fill(rect ?? CGRect(origin: .zero, size: size))
    }

    /// vertical 在 `rect`（默认整张图）里从上到下铺一道渐变。
    func vertical(_ stops: [(CGFloat, CGColor)], in rect: CGRect? = nil) {
        let area = rect ?? CGRect(origin: .zero, size: size)
        guard let gradient = gradient(stops) else { return }
        ctx.saveGState()
        ctx.clip(to: area)
        ctx.drawLinearGradient(
            gradient, start: CGPoint(x: area.midX, y: area.minY), end: CGPoint(x: area.midX, y: area.maxY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    func linear(_ stops: [(CGFloat, CGColor)], from start: CGPoint, to end: CGPoint, in rect: CGRect? = nil) {
        guard let gradient = gradient(stops) else { return }
        ctx.saveGState()
        if let rect { ctx.clip(to: rect) }
        ctx.drawLinearGradient(
            gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// glow 在 `center` 画一团柔光：中心是 `color`，到 `radius` 处渐渐透明。`squash` 小于 1 时压成横向的椭圆（云、地平线上的光）。
    func glow(_ center: CGPoint, radius: CGFloat, color: CGColor, squash: CGFloat = 1) {
        guard let gradient = gradient([(0, color), (1, Self.faded(color))]) else { return }
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1, y: squash)
        ctx.drawRadialGradient(
            gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    /// disc 画一个实心圆，`color` 的透明度照样生效。
    func disc(_ center: CGPoint, radius: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    func ellipse(_ center: CGPoint, rx: CGFloat, ry: CGFloat, color: CGColor, angle: CGFloat = 0) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
        ctx.restoreGState()
    }

    func rounded(_ rect: CGRect, radius: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
    }

    func stroke(_ points: [CGPoint], width: CGFloat, color: CGColor) {
        guard let first = points.first else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: first)
        for point in points.dropFirst() { ctx.addLine(to: point) }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: 山脊

    /// ridge 画一道起伏的山脊并填充到画布底部。`roughness` 越大越崎岖；返回每个采样点的山脊线高度，供在上面再摆别的东西。
    @discardableResult
    mutating func ridge(
        baseline: CGFloat, amplitude: CGFloat, roughness: Double = 0.55, color: CGColor,
        fadeTo bottomColor: CGColor? = nil
    ) -> [CGPoint] {
        let heights = midpointDisplacement(levels: 7, roughness: roughness)
        let step = w / CGFloat(heights.count - 1)
        var line: [CGPoint] = []
        for (index, height) in heights.enumerated() {
            line.append(CGPoint(x: CGFloat(index) * step, y: baseline - amplitude * CGFloat(height)))
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: h))
        for point in line { path.addLine(to: point) }
        path.addLine(to: CGPoint(x: w, y: h))
        path.closeSubpath()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if let bottomColor {
            vertical([(0, color), (1, bottomColor)], in: CGRect(x: 0, y: baseline - amplitude, width: w, height: h))
        } else {
            fill(color)
        }
        ctx.restoreGState()
        return line
    }

    /// midpointDisplacement 用中点位移法生成 2^levels + 1 个 0…1 之间的起伏值，两端不固定，看起来像连绵的山。
    private mutating func midpointDisplacement(levels: Int, roughness: Double) -> [Double] {
        let count = (1 << levels) + 1
        var values = [Double](repeating: 0, count: count)
        values[0] = rng.value(in: 0.2...0.6)
        values[count - 1] = rng.value(in: 0.2...0.6)
        var spread = 0.5
        var stride = count - 1
        while stride > 1 {
            let half = stride / 2
            var index = half
            while index < count {
                let average = (values[index - half] + values[min(index + half, count - 1)]) / 2
                values[index] = average + rng.value(in: -spread...spread)
                index += stride
            }
            spread *= roughness
            stride = half
        }
        let low = values.min() ?? 0
        let span = max(0.0001, (values.max() ?? 1) - low)
        return values.map { ($0 - low) / span }
    }

    // MARK: 散景

    /// bokeh 撒一把失焦的光斑：每一颗是柔和的圆，边缘略亮，像镜头虚化后的灯光。
    mutating func bokeh(
        count: Int, hues: [Double], radius: ClosedRange<CGFloat>, alpha: ClosedRange<Double>, region: CGRect? = nil
    ) {
        let area = region ?? CGRect(origin: .zero, size: size)
        for _ in 0..<count {
            let center = CGPoint(x: r(area.minX...area.maxX), y: r(area.minY...area.maxY))
            let spot = r(radius) * w
            let strength = rng.value(in: alpha)
            let color = Self.hsb(rng.pick(hues), rng.value(in: 0.35...0.85), rng.value(in: 0.85...1))
            glow(center, radius: spot, color: Self.faded(color, to: strength * 0.55))
            ctx.saveGState()
            ctx.setStrokeColor(Self.faded(color, to: strength))
            ctx.setLineWidth(max(1, spot * 0.06))
            ctx.strokeEllipse(
                in: CGRect(x: center.x - spot * 0.9, y: center.y - spot * 0.9, width: spot * 1.8, height: spot * 1.8))
            ctx.restoreGState()
        }
    }

    // MARK: 收尾

    /// finish 给整张图罩上一层暗角，再撒一点胶片颗粒，让程序画的东西更像拍出来的。
    func finish() {
        let center = CGPoint(x: w / 2, y: h / 2)
        let reach = (w * w + h * h).squareRoot() / 2
        if let gradient = gradient([
            (0, Self.hsb(0, 0, 0, 0)), (0.6, Self.hsb(0, 0, 0, 0)), (1, Self.hsb(0, 0, 0, 0.34)),
        ]) {
            ctx.saveGState()
            ctx.drawRadialGradient(
                gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: reach, options: [])
            ctx.restoreGState()
        }
        if let grain = Grain.tile {
            ctx.saveGState()
            ctx.setAlpha(0.06)
            ctx.draw(grain, in: CGRect(origin: .zero, size: size), byTiling: true)
            ctx.restoreGState()
        }
    }
}

/// Grain 是一小块随机明暗的噪点，平铺在画面上当胶片颗粒；全局只生成一次。
private enum Grain {
    static let tile: CGImage? = make()

    private static func make() -> CGImage? {
        let side = 96
        var rng = MockRandom(seed: 0x6772_6169_6e)
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<(side * side) {
            let value = UInt8(truncatingIfNeeded: rng.int(in: 0...255))
            // 预乘的 RGBA：灰度值同时是三个颜色分量与透明度。
            pixels[index * 4] = value
            pixels[index * 4 + 1] = value
            pixels[index * 4 + 2] = value
            pixels[index * 4 + 3] = value
        }
        return pixels.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        }
    }
}
