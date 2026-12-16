import CoreGraphics
import Foundation

private func tint(_ hue: Double, _ saturation: Double, _ brightness: Double, _ alpha: Double = 1) -> CGColor {
    Brush.hsb(hue, saturation, brightness, alpha)
}

/// 十种题材的画法。每一种都只靠渐变、柔光、起伏的剪影与失焦的光斑，不追求写实，但要像一张构图完整的照片：
/// 有天空与地面、有主体、有远近的层次。随机的只有位置、色相与数量，种子相同画出来就相同。
extension Brush {
    // MARK: 日落

    mutating func paintSunset() {
        let cool = rng.value(in: 0.60...0.76)
        let warm = rng.value(in: 0.0...0.07)
        let horizon = h * r(0.58...0.70)
        let sky = CGRect(x: 0, y: 0, width: w, height: horizon)
        vertical(
            [
                (0, tint(cool, 0.75, 0.28)), (0.4, tint(cool + 0.2, 0.55, 0.62)), (0.72, tint(warm + 0.02, 0.7, 1)),
                (1, tint(warm + 0.1, 0.45, 1)),
            ], in: sky)
        let sun = CGPoint(x: w * r(0.3...0.7), y: horizon - h * r(0.0...0.06))
        glow(sun, radius: w * 0.9, color: tint(warm + 0.04, 0.8, 1, 0.55))
        glow(sun, radius: w * 0.34, color: tint(0.12, 0.4, 1, 0.9))
        disc(sun, radius: w * 0.045, color: tint(0.13, 0.12, 1))
        for _ in 0..<7 {
            let y = r(horizon * 0.2...horizon * 0.95)
            let height = y / horizon
            glow(
                CGPoint(x: r(0...w), y: y), radius: w * r(0.18...0.45),
                color: tint(0.02 - (1 - height) * 0.2, 0.55, 1, 0.38), squash: r(0.1...0.22))
        }
        ridge(baseline: horizon + h * 0.02, amplitude: h * 0.07, roughness: 0.5, color: tint(cool, 0.5, 0.34))
        vertical(
            [(0, tint(warm, 0.6, 1, 0)), (1, tint(warm, 0.6, 1, 0.22))],
            in: CGRect(x: 0, y: horizon - h * 0.02, width: w, height: h * 0.12))
        ridge(baseline: horizon + h * 0.11, amplitude: h * 0.06, roughness: 0.5, color: tint(cool + 0.02, 0.55, 0.15))
    }

    // MARK: 城市天际线

    mutating func paintSkyline() {
        let horizon = h * r(0.74...0.82)
        let sky = rng.value(in: 0.6...0.7)
        vertical(
            [
                (0, tint(sky, 0.65, 0.26)), (0.55, tint(sky + 0.12, 0.5, 0.6)), (0.85, tint(0.02, 0.5, 0.98)),
                (1, tint(0.09, 0.4, 1)),
            ], in: CGRect(x: 0, y: 0, width: w, height: horizon))
        glow(CGPoint(x: w * r(0.3...0.7), y: horizon), radius: w * 0.8, color: tint(0.06, 0.7, 1, 0.5), squash: 0.5)
        var x = -w * 0.02
        while x < w {
            let width = w * r(0.05...0.11)
            let height = h * r(0.1...0.34)
            fill(tint(sky, 0.35, 0.4, 0.85), CGRect(x: x, y: horizon - height, width: width, height: height + h * 0.05))
            x += width * r(0.9...1.1)
        }
        x = -w * 0.03
        var tower = false
        while x < w {
            let width = w * r(0.07...0.14)
            var height = h * r(0.16...0.46)
            let isTower = !tower && x > w * 0.3 && rng.chance(0.45)
            if isTower {
                tower = true
                height = h * 0.6
            }
            let rect = CGRect(x: x, y: horizon - height, width: width, height: height + h * 0.2)
            fill(tint(sky + 0.02, 0.5, 0.11), rect)
            if isTower {
                stroke(
                    [CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.midX, y: rect.minY - h * 0.07)],
                    width: max(1, w * 0.006), color: tint(sky + 0.02, 0.5, 0.11))
                disc(CGPoint(x: rect.midX, y: rect.minY - h * 0.07), radius: w * 0.008, color: tint(0.0, 0.8, 1, 0.95))
            }
            windows(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height))
            x += width + w * r(0.0...0.01)
        }
        fill(tint(sky, 0.5, 0.07), CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        for _ in 0..<14 {
            let streakX = r(0...w)
            stroke(
                [CGPoint(x: streakX, y: horizon + h * 0.01), CGPoint(x: streakX, y: horizon + h * r(0.04...0.16))],
                width: max(1, w * r(0.004...0.012)), color: tint(r(0.06...0.14), 0.6, 1, r(0.15...0.4)))
        }
    }

    /// windows 在一栋楼的立面上随机点亮几扇窗。
    private mutating func windows(in facade: CGRect) {
        let columns = max(2, Int(facade.width / (w * 0.02)))
        let rows = max(3, Int(facade.height / (h * 0.024)))
        let cellW = facade.width / CGFloat(columns)
        let cellH = facade.height / CGFloat(rows)
        for row in 0..<rows {
            for column in 0..<columns where rng.chance(0.3) {
                let window = CGRect(
                    x: facade.minX + (CGFloat(column) + 0.28) * cellW, y: facade.minY + (CGFloat(row) + 0.3) * cellH,
                    width: cellW * 0.44, height: cellH * 0.4)
                fill(tint(0.11, 0.55, 1, rng.value(in: 0.5...0.95)), window)
            }
        }
    }

    // MARK: 夜景灯光

    mutating func paintNightLights() {
        let hue = rng.value(in: 0.62...0.78)
        vertical([(0, tint(hue, 0.7, 0.1)), (1, tint(hue + 0.05, 0.75, 0.22))])
        glow(CGPoint(x: w * 0.5, y: h * 0.72), radius: w, color: tint(0.95, 0.6, 0.45, 0.4), squash: 0.7)
        let palette = [0.08, 0.11, 0.02, 0.55, 0.92, 0.14]
        bokeh(
            count: 34, hues: palette, radius: 0.03...0.1, alpha: 0.18...0.55,
            region: CGRect(x: 0, y: h * 0.25, width: w, height: h * 0.7))
        bokeh(count: 40, hues: palette, radius: 0.008...0.028, alpha: 0.3...0.8)
        for _ in 0..<14 {
            disc(CGPoint(x: r(0...w), y: r(h * 0.3...h)), radius: w * r(0.003...0.009), color: tint(0.12, 0.15, 1, 0.9))
        }
    }

    // MARK: 山

    mutating func paintMountains() {
        vertical(
            [(0, tint(0.58, 0.55, 0.96)), (1, tint(0.56, 0.12, 1))], in: CGRect(x: 0, y: 0, width: w, height: h * 0.75))
        glow(CGPoint(x: w * 0.78, y: h * 0.16), radius: w * 0.6, color: tint(0.13, 0.25, 1, 0.55))
        let layers: [(base: CGFloat, amplitude: CGFloat, color: CGColor)] = [
            (0.46, 0.2, tint(0.60, 0.22, 0.88)), (0.58, 0.22, tint(0.58, 0.35, 0.66)),
            (0.70, 0.2, tint(0.52, 0.4, 0.46)),
            (0.82, 0.16, tint(0.42, 0.5, 0.3)), (0.94, 0.12, tint(0.35, 0.6, 0.16)),
        ]
        for layer in layers {
            ridge(baseline: h * layer.base, amplitude: h * layer.amplitude, roughness: 0.58, color: layer.color)
            vertical(
                [(0, tint(0.58, 0.1, 1, 0)), (1, tint(0.58, 0.1, 1, 0.45))],
                in: CGRect(x: 0, y: h * layer.base - h * 0.04, width: w, height: h * 0.12))
        }
    }

    // MARK: 树林

    mutating func paintForest() {
        vertical(
            [(0, tint(0.55, 0.3, 1)), (1, tint(0.16, 0.25, 1))], in: CGRect(x: 0, y: 0, width: w, height: h * 0.6))
        ridge(baseline: h * 0.5, amplitude: h * 0.1, roughness: 0.5, color: tint(0.38, 0.28, 0.72))
        for _ in 0..<26 {
            glow(
                CGPoint(x: r(0...w), y: h * r(0.48...0.6)), radius: w * r(0.04...0.08),
                color: tint(rng.value(in: 0.27...0.36), 0.45, rng.value(in: 0.4...0.6), 0.95))
        }
        vertical(
            [(0, tint(0.24, 0.5, 0.75)), (1, tint(0.3, 0.65, 0.35))],
            in: CGRect(x: 0, y: h * 0.56, width: w, height: h * 0.44))
        for _ in 0..<4 {
            let x = r(-w * 0.1...w * 0.7)
            ctx.saveGState()
            ctx.setFillColor(tint(0.13, 0.1, 1, 0.09))
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x + w * 0.12, y: 0))
            ctx.addLine(to: CGPoint(x: x + w * 0.55, y: h * 0.85))
            ctx.addLine(to: CGPoint(x: x + w * 0.3, y: h * 0.85))
            ctx.fillPath()
            ctx.restoreGState()
        }
        let trees = rng.int(in: 4...6)
        for index in 0..<trees {
            let x = w * (CGFloat(index) + 0.5) / CGFloat(trees) + r(-w * 0.04...w * 0.04)
            let base = h * r(0.8...0.97)
            let trunkHeight = h * r(0.22...0.4)
            let trunkWidth = w * r(0.02...0.035)
            rounded(
                CGRect(x: x - trunkWidth / 2, y: base - trunkHeight, width: trunkWidth, height: trunkHeight),
                radius: trunkWidth / 2, color: tint(0.07, 0.55, 0.18))
            for puff in 0..<4 {
                let center = CGPoint(
                    x: x + r(-w * 0.07...w * 0.07),
                    y: base - trunkHeight - CGFloat(puff) * h * 0.035 + r(-h * 0.03...h * 0.03))
                let radius = w * r(0.1...0.17)
                disc(center, radius: radius, color: tint(0.30, 0.6, 0.26))
                glow(
                    CGPoint(x: center.x - radius * 0.2, y: center.y - radius * 0.3), radius: radius * 0.9,
                    color: tint(0.27, 0.5, 0.78, 0.75))
            }
        }
    }

    // MARK: 美食

    mutating func paintFood() {
        vertical([(0, tint(0.075, 0.55, 0.62)), (1, tint(0.06, 0.65, 0.36))])
        for _ in 0..<46 {
            let y = r(0...h)
            stroke(
                [CGPoint(x: 0, y: y), CGPoint(x: w, y: y + r(-h * 0.01...h * 0.01))], width: r(0.5...2.5),
                color: tint(0.06, 0.7, 0.2, rng.value(in: 0.05...0.14)))
        }
        let center = CGPoint(x: w * 0.5 + r(-w * 0.05...w * 0.05), y: h * 0.5 + r(-h * 0.05...h * 0.05))
        let radius = min(w, h) * 0.36
        glow(
            CGPoint(x: center.x + radius * 0.08, y: center.y + radius * 0.12), radius: radius * 1.3,
            color: tint(0.05, 0.7, 0.08, 0.55))
        disc(center, radius: radius, color: tint(0.1, 0.04, 0.97))
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        ctx.clip()
        linear(
            [(0, tint(0.1, 0.02, 1)), (1, tint(0.1, 0.12, 0.84))],
            from: CGPoint(x: center.x - radius, y: center.y - radius),
            to: CGPoint(x: center.x + radius, y: center.y + radius))
        ctx.restoreGState()
        disc(center, radius: radius * 0.74, color: tint(0.1, 0.05, 0.94))
        let foods: [(Double, Double, Double)] = [
            (0.01, 0.8, 0.85), (0.3, 0.65, 0.65), (0.13, 0.75, 0.97), (0.07, 0.6, 0.55), (0.06, 0.8, 0.95),
        ]
        for _ in 0..<rng.int(in: 8...12) {
            let angle = r(0...(2 * .pi))
            let distance = r(0...radius * 0.5)
            let position = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
            let size = radius * r(0.1...0.22)
            let tone = rng.pick(foods)
            ellipse(position, rx: size, ry: size * r(0.6...1), color: tint(tone.0, tone.1, tone.2), angle: r(0...(.pi)))
            ellipse(
                CGPoint(x: position.x - size * 0.25, y: position.y - size * 0.3), rx: size * 0.4, ry: size * 0.2,
                color: tint(0, 0, 1, 0.35))
        }
        let cup = CGPoint(x: w * 0.9, y: h * 0.1)
        disc(cup, radius: radius * 0.42, color: tint(0.1, 0.03, 0.95))
        disc(cup, radius: radius * 0.32, color: tint(0.07, 0.7, 0.25))
        glow(
            CGPoint(x: cup.x - radius * 0.1, y: cup.y - radius * 0.1), radius: radius * 0.25,
            color: tint(0.1, 0.3, 0.7, 0.7))
        stroke(
            [CGPoint(x: w * 0.04, y: h * 0.93), CGPoint(x: w * 0.5, y: h * 0.8)], width: w * 0.012,
            color: tint(0.08, 0.45, 0.28))
        stroke(
            [CGPoint(x: w * 0.09, y: h * 0.97), CGPoint(x: w * 0.55, y: h * 0.84)], width: w * 0.012,
            color: tint(0.08, 0.45, 0.28))
    }

    // MARK: 花

    mutating func paintFlowers() {
        vertical([(0, tint(0.34, 0.45, 0.58)), (1, tint(0.3, 0.6, 0.24))])
        bokeh(count: 22, hues: [0.16, 0.3, 0.33, 0.12], radius: 0.04...0.12, alpha: 0.12...0.3)
        let hue = rng.pick([0.93, 0.97, 0.0, 0.12, 0.78, 0.9])
        let center = CGPoint(x: w * r(0.4...0.6), y: h * r(0.42...0.55))
        let reach = min(w, h) * 0.34
        let count = rng.int(in: 9...13)
        for layer in 0..<2 {
            let length = reach * (layer == 0 ? 1 : 0.72)
            let breadth = length * 0.44
            let turn = layer == 0 ? 0 : CGFloat.pi / CGFloat(count)
            for index in 0..<count {
                let angle = 2 * CGFloat.pi * CGFloat(index) / CGFloat(count) + turn
                ctx.saveGState()
                ctx.translateBy(x: center.x, y: center.y)
                ctx.rotate(by: angle)
                ctx.addEllipse(in: CGRect(x: 0, y: -breadth / 2, width: length, height: breadth))
                ctx.clip()
                linear(
                    [
                        (0, tint(hue, layer == 0 ? 0.2 : 0.3, 1)),
                        (1, tint(hue, layer == 0 ? 0.6 : 0.75, layer == 0 ? 0.93 : 0.85)),
                    ],
                    from: .zero, to: CGPoint(x: length, y: 0))
                ctx.restoreGState()
                stroke(
                    [
                        CGPoint(x: center.x + cos(angle) * length * 0.2, y: center.y + sin(angle) * length * 0.2),
                        CGPoint(x: center.x + cos(angle) * length * 0.9, y: center.y + sin(angle) * length * 0.9),
                    ], width: max(1, w * 0.003), color: tint(hue, 0.5, 0.7, 0.18))
            }
        }
        glow(center, radius: reach * 0.26, color: tint(0.14, 0.9, 1))
        disc(center, radius: reach * 0.15, color: tint(0.1, 0.9, 0.8))
        for _ in 0..<26 {
            let angle = r(0...(2 * .pi))
            let distance = r(0...reach * 0.14)
            disc(
                CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance),
                radius: reach * 0.012,
                color: tint(0.07, 0.8, 0.45, 0.8))
        }
    }

    // MARK: 海

    mutating func paintSea() {
        let horizon = h * r(0.42...0.52)
        vertical(
            [(0, tint(0.58, 0.55, 0.98)), (1, tint(0.55, 0.1, 1))], in: CGRect(x: 0, y: 0, width: w, height: horizon))
        for _ in 0..<5 {
            glow(
                CGPoint(x: r(0...w), y: r(horizon * 0.15...horizon * 0.8)), radius: w * r(0.15...0.35),
                color: tint(0, 0, 1, 0.55), squash: 0.35)
        }
        vertical(
            [(0, tint(0.5, 0.5, 0.9)), (0.4, tint(0.53, 0.7, 0.7)), (1, tint(0.58, 0.85, 0.38))],
            in: CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        let sunX = w * r(0.3...0.7)
        for index in 0..<70 {
            let t = CGFloat(index) / 70
            let y = horizon + t * (h - horizon) * 0.85
            let spread = w * (0.02 + 0.22 * t)
            let x = sunX + r(-spread...spread)
            let length = spread * r(0.3...1)
            stroke(
                [CGPoint(x: x - length, y: y), CGPoint(x: x + length, y: y)], width: h * 0.003 * (1 + t),
                color: tint(0, 0, 1, (0.15 + 0.5 * Double(1 - t)) * rng.value(in: 0.4...1)))
        }
        for _ in 0..<80 {
            let y = r(horizon...h * 0.92)
            let x = r(0...w)
            let length = w * r(0.03...0.12)
            stroke(
                [CGPoint(x: x, y: y), CGPoint(x: x + length, y: y)], width: max(1, h * 0.002),
                color: rng.chance(0.5) ? tint(0, 0, 1, 0.14) : tint(0.58, 0.9, 0.3, 0.14))
        }
        let boat = CGPoint(x: w * r(0.15...0.85), y: horizon)
        ctx.saveGState()
        ctx.setFillColor(tint(0, 0, 1, 0.92))
        ctx.move(to: CGPoint(x: boat.x, y: boat.y - h * 0.03))
        ctx.addLine(to: CGPoint(x: boat.x + w * 0.02, y: boat.y - h * 0.002))
        ctx.addLine(to: CGPoint(x: boat.x, y: boat.y - h * 0.002))
        ctx.fillPath()
        ctx.restoreGState()
        let shore = h * 0.9
        let phase = r(0...6)
        var edge: [CGPoint] = []
        var x: CGFloat = 0
        while x <= w + 6 {
            edge.append(CGPoint(x: x, y: shore + sin(x * 0.02 + phase) * h * 0.012 - x / w * h * 0.03))
            x += 6
        }
        ctx.saveGState()
        let sand = CGMutablePath()
        sand.move(to: CGPoint(x: 0, y: h))
        for point in edge { sand.addLine(to: point) }
        sand.addLine(to: CGPoint(x: w, y: h))
        sand.closeSubpath()
        ctx.addPath(sand)
        ctx.clip()
        vertical(
            [(0, tint(0.1, 0.25, 0.97)), (1, tint(0.09, 0.4, 0.74))],
            in: CGRect(x: 0, y: h * 0.8, width: w, height: h * 0.2))
        ctx.restoreGState()
        stroke(edge, width: h * 0.006, color: tint(0, 0, 1, 0.85))
        stroke(edge.map { CGPoint(x: $0.x, y: $0.y - h * 0.014) }, width: h * 0.003, color: tint(0, 0, 1, 0.4))
    }

    // MARK: 咖啡

    mutating func paintCafe() {
        vertical([(0, tint(0.08, 0.55, 0.34)), (1, tint(0.06, 0.6, 0.14))])
        bokeh(
            count: 26, hues: [0.09, 0.12, 0.07, 0.15], radius: 0.02...0.07, alpha: 0.1...0.3,
            region: CGRect(x: 0, y: 0, width: w, height: h * 0.55))
        let window = CGRect(x: w * 0.1, y: h * 0.07, width: w * 0.55, height: h * 0.36)
        glow(CGPoint(x: window.midX, y: window.midY), radius: w * 0.8, color: tint(0.12, 0.3, 1, 0.35), squash: 0.7)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: window, cornerWidth: w * 0.02, cornerHeight: w * 0.02, transform: nil))
        ctx.clip()
        vertical([(0, tint(0.55, 0.25, 1)), (1, tint(0.12, 0.15, 1))], in: window)
        ctx.restoreGState()
        let bar = max(2, w * 0.012)
        stroke(
            [CGPoint(x: window.midX, y: window.minY), CGPoint(x: window.midX, y: window.maxY)], width: bar,
            color: tint(0.07, 0.6, 0.2, 0.85))
        stroke(
            [CGPoint(x: window.minX, y: window.midY), CGPoint(x: window.maxX, y: window.midY)], width: bar,
            color: tint(0.07, 0.6, 0.2, 0.85))
        let top = h * 0.5
        vertical(
            [(0, tint(0.075, 0.6, 0.55)), (1, tint(0.06, 0.7, 0.22))],
            in: CGRect(x: 0, y: top, width: w, height: h - top))
        stroke([CGPoint(x: 0, y: top), CGPoint(x: w, y: top)], width: 2, color: tint(0.09, 0.4, 0.9, 0.5))
        let center = CGPoint(x: w * 0.5, y: h * 0.73)
        let radius = w * 0.2
        glow(
            CGPoint(x: center.x + radius * 0.1, y: center.y + radius * 0.2), radius: radius * 1.9,
            color: tint(0.05, 0.7, 0.04, 0.6))
        disc(center, radius: radius * 1.5, color: tint(0.1, 0.03, 0.96))
        disc(center, radius: radius * 1.2, color: tint(0.1, 0.05, 0.9))
        rounded(
            CGRect(x: center.x + radius * 0.85, y: center.y - radius * 0.2, width: radius * 0.75, height: radius * 0.4),
            radius: radius * 0.2, color: tint(0.1, 0.04, 0.97))
        disc(center, radius: radius, color: tint(0.1, 0.04, 0.98))
        disc(center, radius: radius * 0.88, color: tint(0.07, 0.7, 0.25))
        disc(center, radius: radius * 0.8, color: tint(0.08, 0.55, 0.42))
        // 奶泡拉出的一颗爱心：两瓣圆加一个朝下的尖。
        let foam = tint(0.1, 0.2, 0.96)
        let lobe = radius * 0.3
        disc(CGPoint(x: center.x - lobe * 0.92, y: center.y - lobe * 0.5), radius: lobe, color: foam)
        disc(CGPoint(x: center.x + lobe * 0.92, y: center.y - lobe * 0.5), radius: lobe, color: foam)
        ctx.setFillColor(foam)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: center.x - lobe * 1.78, y: center.y - lobe * 0.18))
        ctx.addLine(to: CGPoint(x: center.x, y: center.y + lobe * 2.15))
        ctx.addLine(to: CGPoint(x: center.x + lobe * 1.78, y: center.y - lobe * 0.18))
        ctx.closePath()
        ctx.fillPath()
        ellipse(
            CGPoint(x: center.x - radius * 0.3, y: center.y - radius * 0.35), rx: radius * 0.22, ry: radius * 0.08,
            color: tint(0, 0, 1, 0.3), angle: -0.5)
    }

    // MARK: 街景

    mutating func paintStreet() {
        let dusk = rng.chance(0.5)
        vertical(
            [(0, tint(0.62, 0.5, dusk ? 0.35 : 0.95)), (1, tint(0.08, 0.4, dusk ? 0.85 : 1))],
            in: CGRect(x: 0, y: 0, width: w, height: h * 0.4))
        let ground = h * 0.84
        var x = -w * 0.02
        while x < w {
            let width = w * r(0.2...0.32)
            let top = h * r(0.16...0.38)
            let facade = CGRect(x: x, y: top, width: width, height: ground - top)
            fill(
                tint(
                    rng.value(in: 0.0...0.15), rng.value(in: 0.25...0.5),
                    dusk ? rng.value(in: 0.35...0.55) : rng.value(in: 0.78...0.95)), facade)
            let rows = max(2, Int((ground - top - h * 0.3) / (h * 0.09)))
            for row in 0..<rows {
                for column in 0..<3 {
                    let window = CGRect(
                        x: facade.minX + width * (0.12 + CGFloat(column) * 0.3),
                        y: top + h * 0.03 + CGFloat(row) * h * 0.09,
                        width: width * 0.18, height: h * 0.05)
                    fill(dusk && rng.chance(0.6) ? tint(0.11, 0.6, 1, 0.9) : tint(0.6, 0.3, 0.3, 0.8), window)
                }
            }
            let awning = CGRect(x: x, y: ground - h * 0.25, width: width, height: h * 0.045)
            let stripes = 6
            for stripe in 0..<stripes {
                fill(
                    stripe % 2 == 0 ? tint(0.01, 0.75, 0.85) : tint(0.1, 0.05, 0.97),
                    CGRect(
                        x: awning.minX + awning.width * CGFloat(stripe) / CGFloat(stripes), y: awning.minY,
                        width: awning.width / CGFloat(stripes), height: awning.height))
            }
            fill(
                tint(0.07, 0.5, dusk ? 0.2 : 0.4),
                CGRect(x: x + width * 0.1, y: ground - h * 0.2, width: width * 0.8, height: h * 0.2))
            glow(
                CGPoint(x: x + width * 0.5, y: ground - h * 0.1), radius: width * 0.5,
                color: tint(0.1, 0.5, 1, dusk ? 0.55 : 0.2))
            x += width + w * 0.004
        }
        let lanterns = rng.int(in: 5...8)
        var previous: CGPoint?
        for index in 0..<lanterns {
            let t = CGFloat(index) / CGFloat(lanterns - 1)
            let point = CGPoint(x: t * w, y: h * 0.46 + sin(t * .pi) * h * 0.05)
            if let previous { stroke([previous, point], width: max(1, w * 0.003), color: tint(0.05, 0.4, 0.15, 0.8)) }
            previous = point
            glow(CGPoint(x: point.x, y: point.y + h * 0.02), radius: w * 0.09, color: tint(0.03, 0.8, 1, 0.5))
            ellipse(
                CGPoint(x: point.x, y: point.y + h * 0.02), rx: w * 0.026, ry: w * 0.032, color: tint(0.01, 0.85, 0.9))
        }
        vertical(
            [(0, tint(0.62, 0.2, 0.18)), (1, tint(0.62, 0.25, 0.08))],
            in: CGRect(x: 0, y: ground, width: w, height: h - ground))
        for _ in 0..<8 {
            let streak = r(0...w)
            stroke(
                [CGPoint(x: streak, y: ground + h * 0.01), CGPoint(x: streak, y: ground + h * r(0.03...0.12))],
                width: max(1, w * r(0.006...0.02)), color: tint(r(0.0...0.12), 0.6, 1, r(0.12...0.3)))
        }
    }
}
