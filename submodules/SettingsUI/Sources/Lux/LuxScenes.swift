import Foundation
import UIKit
import Display

/// The pictures behind the styles. The same code draws the chat background and the small samples in the list of styles.
enum LuxScene {
    case plain
    case glass
    case winter
    case sunset
    case vice
    case matrix
}

func luxSceneImage(_ style: LuxStyle, size: CGSize, scale: CGFloat) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = true
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
        let canvas = LuxCanvas(context: renderer.cgContext, size: size)
        switch style.scene {
        case .plain:
            canvas.gradient(CGRect(origin: CGPoint(), size: size), style.background)
        case .glass:
            canvas.drawGlass()
        case .winter:
            canvas.drawWinter()
        case .sunset:
            canvas.drawSunset()
        case .vice:
            canvas.drawVice()
        case .matrix:
            canvas.drawMatrix()
        }
    }
}

private final class LuxCanvas {
    private let context: CGContext
    private let w: CGFloat
    private let h: CGFloat
    private var state: UInt64 = 0x9E3779B97F4A7C15

    init(context: CGContext, size: CGSize) {
        self.context = context
        self.w = size.width
        self.h = size.height
    }

    private var unit: CGFloat {
        return min(self.w, self.h)
    }

    /// The next number from 0 to 1. The row of numbers is always the same, and so is the picture.
    private func part() -> CGFloat {
        self.state ^= self.state << 13
        self.state ^= self.state >> 7
        self.state ^= self.state << 17
        return CGFloat(self.state >> 40) / 16777216.0
    }

    private func below(_ limit: Int) -> Int {
        return min(Int(self.part() * CGFloat(limit)), limit - 1)
    }

    private func color(_ argb: UInt32, _ part: CGFloat = 1.0) -> CGColor {
        return UIColor(rgb: argb, alpha: CGFloat(argb >> 24) / 255.0 * part).cgColor
    }

    private func fill(_ argb: UInt32, _ part: CGFloat = 1.0) {
        self.context.setFillColor(self.color(argb, part))
    }

    func gradient(_ rect: CGRect, _ colors: [UInt32], _ stops: [CGFloat]? = nil) {
        let places: [CGFloat] = stops ?? colors.indices.map { index -> CGFloat in
            return CGFloat(index) / CGFloat(max(colors.count - 1, 1))
        }
        let values: [CGColor] = colors.map { self.color($0) }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: values as CFArray, locations: places) else {
            return
        }
        self.context.saveGState()
        self.context.clip(to: rect)
        self.context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.minX, y: rect.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        self.context.restoreGState()
    }

    private func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ argb: UInt32) {
        let places: [CGFloat] = [0.0, 0.45, 1.0]
        let values: [CGColor] = [self.color(argb), self.color(argb, 0.55), self.color(argb, 0.0)]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: values as CFArray, locations: places) else {
            return
        }
        let center = CGPoint(x: x, y: y)
        self.context.drawRadialGradient(gradient, startCenter: center, startRadius: 0.0, endCenter: center, endRadius: radius, options: [])
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        self.context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    private func line(_ rect: CGRect, _ radius: CGFloat) {
        let corner = min(radius, min(rect.width, rect.height) / 2.0)
        self.context.addPath(CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil))
        self.context.fillPath()
    }

    // MARK: Liquid glass: big soft lights, as a wallpaper behind the control centre.

    func drawGlass() {
        let w = self.w
        let h = self.h
        let r = max(min(w, h * 1.3), h * 0.42)
        self.gradient(CGRect(x: 0.0, y: 0.0, width: w, height: h), [0xFF0B2A6B, 0xFF33217A, 0xFF5B1F63, 0xFF2A1748])
        self.glow(w * 0.08, h * 0.10, r * 0.80, 0xE02E86FF)
        self.glow(w * 1.00, h * 0.24, r * 0.72, 0xD9A24BFF)
        self.glow(w * 0.00, h * 0.50, r * 0.68, 0xCCFF4F87)
        self.glow(w * 1.00, h * 0.66, r * 0.70, 0xCCFF8B3A)
        self.glow(w * 0.20, h * 0.93, r * 0.72, 0xD914B8C4)
        self.fill(0x3D05060F)
        self.context.fill(CGRect(x: 0.0, y: 0.0, width: w, height: h))
    }

    // MARK: Snowfall: the moon, a forest and snowdrifts.

    private func fir(_ x: CGFloat, _ ground: CGFloat, _ height: CGFloat) {
        for i in 0 ..< 4 {
            let step = CGFloat(i)
            let top = ground - height + height * 0.19 * step
            let half: CGFloat = height * (0.10 + 0.055 * step)
            let low = top + height * 0.36
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x, y: top))
            path.addQuadCurve(to: CGPoint(x: x + half, y: low), control: CGPoint(x: x + half * 0.45, y: low - height * 0.10))
            path.addQuadCurve(to: CGPoint(x: x - half, y: low), control: CGPoint(x: x, y: low - height * 0.055))
            path.addQuadCurve(to: CGPoint(x: x, y: top), control: CGPoint(x: x - half * 0.45, y: low - height * 0.10))
            path.closeSubpath()
            self.context.addPath(path)
            self.context.fillPath()
        }
    }

    private func hills(_ base: CGFloat, _ rise: CGFloat, _ phase: CGFloat) {
        let steps = 24
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0.0, y: self.h))
        for i in 0 ... steps {
            let step = CGFloat(i)
            let first: CGFloat = 0.35 * sin(phase + step * 0.42)
            let second: CGFloat = 0.15 * sin(phase * 2.0 + step * 0.95)
            path.addLine(to: CGPoint(x: self.w * step / CGFloat(steps), y: base - rise * (0.5 + first + second)))
        }
        path.addLine(to: CGPoint(x: self.w, y: self.h))
        path.closeSubpath()
        self.context.addPath(path)
        self.context.fillPath()
    }

    func drawWinter() {
        let w = self.w
        let h = self.h
        let unit = self.unit
        self.gradient(CGRect(x: 0.0, y: 0.0, width: w, height: h), [0xFF0A1B33, 0xFF143458, 0xFF2A5E8E, 0xFF5B93C2], [0.0, 0.38, 0.72, 1.0])
        for _ in 0 ..< 70 {
            self.fill(0xFFFFFFFF, CGFloat(40 + self.below(140)) / 255.0)
            let x = self.part() * w
            let y = self.part() * h * 0.6
            self.circle(x, y, unit * (0.0012 + self.part() * 0.0022))
        }
        self.glow(w * 0.80, h * 0.17, unit * 0.42, 0x59BFE3FF)
        self.fill(0xFFEAF5FF)
        self.circle(w * 0.80, h * 0.17, unit * 0.06)

        self.fill(0xFF1E4A74)
        self.hills(h * 0.86, h * 0.13, 0.6)
        self.fill(0xFF163B5F)
        for i in 0 ..< 17 {
            let x: CGFloat = w * (CGFloat(i) + self.part() * 0.8) / 17.0
            self.fir(x, h * 0.90, h * (0.07 + self.part() * 0.05))
        }
        self.fill(0xFF7FAFD6)
        self.hills(h * 0.92, h * 0.045, 2.1)
        self.fill(0xFF0E2A47)
        self.fir(w * 0.10, h * 0.965, h * 0.20)
        self.fir(w * 0.27, h * 0.975, h * 0.13)
        self.fir(w * 0.93, h * 0.970, h * 0.17)
        self.fill(0xFFCFE4F5)
        self.hills(h * 0.985, h * 0.04, 4.0)
    }

    // MARK: Sunset: the sun going down into the sea.

    func drawSunset() {
        let w = self.w
        let h = self.h
        let unit = self.unit
        let sea = h * 0.70
        self.gradient(CGRect(x: 0.0, y: 0.0, width: w, height: sea), [0xFFFFE9CF, 0xFFFFD2A8, 0xFFFFAE8A, 0xFFFF8E7E], [0.0, 0.40, 0.78, 1.0])
        self.glow(w * 0.5, sea - unit * 0.05, unit * 0.75, 0x99FFF0C0)
        self.fill(0xFFFFF4D2)
        self.circle(w * 0.5, sea - unit * 0.04, unit * 0.17)
        for i in 0 ..< 6 {
            let x: CGFloat = w * (self.part() * 1.1 - 0.2)
            let y: CGFloat = sea * (0.30 + 0.11 * CGFloat(i))
            let length: CGFloat = w * (0.35 + self.part() * 0.4)
            self.fill(i % 2 == 0 ? 0x59FFFFFF : 0x40FF7F78)
            self.line(CGRect(x: x, y: y, width: length, height: unit * 0.022), unit * 0.02)
            self.line(CGRect(x: x + length * 0.2, y: y - unit * 0.018, width: length * 0.5, height: unit * 0.028), unit * 0.02)
        }
        self.gradient(CGRect(x: 0.0, y: sea, width: w, height: h - sea), [0xFFFFA184, 0xFFF58C8C, 0xFFE3809B])
        for _ in 0 ..< 46 {
            // The path of light on the water.
            let depth = self.part()
            let half: CGFloat = unit * (0.05 + 0.22 * depth) * self.part()
            let x: CGFloat = w * 0.5 + (self.part() - 0.5) * unit * (0.24 + 0.35 * depth)
            let y = sea + (h - sea) * depth
            self.fill(0xFFFFF0CF, 0.65 * (1.0 - depth * 0.7))
            self.line(CGRect(x: x - half, y: y, width: 2.0 * half, height: unit * (0.004 + 0.006 * depth)), unit * 0.005)
        }
    }

    // MARK: GTA 6: an evening by the ocean, palms, neon windows and a pink sun.

    private func palm(_ x: CGFloat, _ ground: CGFloat, _ height: CGFloat, _ lean: CGFloat) {
        let topX = x + lean
        let topY = ground - height
        let thick = height * 0.024
        let trunk = CGMutablePath()
        trunk.move(to: CGPoint(x: x - thick * 1.5, y: ground))
        trunk.addQuadCurve(to: CGPoint(x: topX - thick * 0.45, y: topY), control: CGPoint(x: x - thick + lean * 0.15, y: ground - height * 0.55))
        trunk.addLine(to: CGPoint(x: topX + thick * 0.45, y: topY))
        trunk.addQuadCurve(to: CGPoint(x: x + thick * 1.5, y: ground), control: CGPoint(x: x + thick + lean * 0.15, y: ground - height * 0.55))
        trunk.closeSubpath()
        self.context.addPath(trunk)
        self.context.fillPath()

        let leaves: [CGPoint] = [
            CGPoint(x: -1.00, y: 0.42),
            CGPoint(x: -0.98, y: 0.06),
            CGPoint(x: -0.70, y: -0.32),
            CGPoint(x: -0.22, y: -0.50),
            CGPoint(x: 0.28, y: -0.48),
            CGPoint(x: 0.74, y: -0.28),
            CGPoint(x: 1.00, y: 0.10),
            CGPoint(x: 0.96, y: 0.46),
            CGPoint(x: -0.55, y: 0.62),
            CGPoint(x: 0.52, y: 0.64)
        ]
        let size = height * 0.36
        for leaf in leaves {
            // A leaf: a bent spine with teeth hanging from it.
            let end = CGPoint(x: topX + leaf.x * size, y: topY + leaf.y * size)
            let middle = CGPoint(x: topX + leaf.x * size * 0.52, y: topY + min(leaf.y, 0.0) * size * 0.9 - size * 0.20)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: topX, y: topY))
            path.addQuadCurve(to: end, control: middle)
            for i in stride(from: 10, through: 1, by: -1) {
                let t = CGFloat(i) / 10.0
                let u = 1.0 - t
                let first = u * u
                let second = 2.0 * u * t
                let third = t * t
                let spineX: CGFloat = first * topX + second * middle.x + third * end.x
                let spineY: CGFloat = first * topY + second * middle.y + third * end.y
                let hang: CGFloat = sin(CGFloat.pi * min(0.95, t * 0.85 + 0.12))
                path.addLine(to: CGPoint(x: spineX, y: spineY))
                path.addLine(to: CGPoint(x: spineX - leaf.x * size * 0.05, y: spineY + size * 0.20 * hang))
            }
            path.closeSubpath()
            self.context.addPath(path)
            self.context.fillPath()
        }
    }

    func drawVice() {
        let w = self.w
        let h = self.h
        let unit = self.unit
        let sea = h * 0.70
        self.gradient(CGRect(x: 0.0, y: 0.0, width: w, height: sea), [0xFF180A3A, 0xFF4A1678, 0xFFB02A86, 0xFFFF5E78, 0xFFFFA45C], [0.0, 0.34, 0.64, 0.86, 1.0])

        let sunX = w * 0.52
        let sunY = sea - unit * 0.20
        let sun = unit * 0.27
        self.glow(sunX, sunY, unit * 0.62, 0x80FF7AA8)
        // The bright parts between the slits, which get wider towards the water.
        var bands: [CGRect] = []
        var top = sunY - sun
        for i in 0 ..< 5 {
            let step = CGFloat(i)
            let slit: CGFloat = sunY + sun * (0.10 + 0.19 * step)
            bands.append(CGRect(x: sunX - sun, y: top, width: sun * 2.0, height: slit - top))
            top = slit + sun * (0.030 + 0.018 * step)
        }
        bands.append(CGRect(x: sunX - sun, y: top, width: sun * 2.0, height: sunY + sun - top))
        self.context.saveGState()
        self.context.clip(to: bands)
        self.context.addEllipse(in: CGRect(x: sunX - sun, y: sunY - sun, width: sun * 2.0, height: sun * 2.0))
        self.context.clip()
        self.gradient(CGRect(x: sunX - sun, y: sunY - sun, width: sun * 2.0, height: sun * 2.0), [0xFFFFE27A, 0xFFFF4F93])
        self.context.restoreGState()

        self.gradient(CGRect(x: 0.0, y: sea, width: w, height: h - sea), [0xFFD4447F, 0xFF6B1F78, 0xFF1D0B3E])
        for i in 0 ..< 60 {
            let depth = self.part()
            let half: CGFloat = unit * 0.16 * self.part() * (0.4 + depth)
            let x: CGFloat = sunX + (self.part() - 0.5) * unit * (0.55 + 0.5 * depth)
            let y = sea + (h - sea) * depth
            self.fill(i % 4 == 0 ? 0xFF35E0D0 : 0xFFFFB07A, 0.60 * (1.0 - depth * 0.75))
            self.line(CGRect(x: x - half, y: y, width: 2.0 * half, height: unit * (0.004 + 0.005 * depth)), unit * 0.004)
        }

        // The city along the water.
        var x = -unit * 0.02
        let cell = unit * 0.012
        while x < w {
            let width: CGFloat = unit * (0.045 + self.part() * 0.055)
            let aside: CGFloat = min(abs(x + width / 2.0 - sunX) / (w * 0.5), 1.0)
            let height: CGFloat = unit * (0.05 + 0.24 * aside * (0.45 + 0.55 * self.part()))
            self.fill(0xFF2B0F4E)
            self.context.fill(CGRect(x: x, y: sea - height, width: width, height: height))
            var windowY = sea - height + cell
            while windowY < sea - cell {
                var windowX = x + cell * 0.7
                while windowX < x + width - cell {
                    if self.part() < 0.36 {
                        let lights: [UInt32] = [0xCC35E0D0, 0xCCFFD27A, 0xCCFF7AB8]
                        self.fill(lights[self.below(lights.count)])
                        self.context.fill(CGRect(x: windowX, y: windowY, width: cell * 0.6, height: cell * 0.75))
                    }
                    windowX += cell * 1.5
                }
                windowY += cell * 1.7
            }
            x += width + unit * 0.004
        }

        self.fill(0xFF10041F)
        self.palm(w * 0.02, h * 1.02, h * 0.60, w * 0.17)
        self.palm(w * 0.20, h * 1.02, h * 0.40, w * 0.09)
        self.palm(w * 1.00, h * 1.02, h * 0.50, -w * 0.12)
    }

    // MARK: Hacker: columns of green signs on black.

    func drawMatrix() {
        let w = self.w
        let h = self.h
        let signs = Array("01001101ABCDEF<>/{}[]#$%&*+=:;アイウエオカキクケコサシスセソタチツテト")
        self.fill(0xFF010502)
        self.context.fill(CGRect(x: 0.0, y: 0.0, width: w, height: h))
        self.glow(w * 0.5, h * 0.35, max(w, h * 0.5), 0x2622E05A)

        let step = min(max(w / 27.0, 6.0), 16.0)
        let row = step * 1.22
        let font = UIFont(name: "Menlo-Regular", size: step) ?? UIFont.systemFont(ofSize: step)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        var x: CGFloat = 0.0
        while x < w {
            for _ in 0 ..< 3 {
                let length = 7 + self.below(20)
                let head = self.part() * h * 1.25
                for i in 0 ..< length {
                    let sign = String(signs[self.below(signs.count)])
                    let y = head - CGFloat(i) * row
                    if y < 0.0 || y > h + row {
                        continue
                    }
                    let light: CGFloat = 1.0 - CGFloat(i) / CGFloat(length)
                    let alpha: CGFloat = (150.0 * light * light + 10.0) / 255.0
                    let color = i == 0 ? UIColor(argb: 0xE6D8FFE4) : UIColor(rgb: 0x22E05A, alpha: alpha)
                    (sign as NSString).draw(in: CGRect(x: x - step, y: y - row, width: step * 3.0, height: row), withAttributes: [
                        .font: font,
                        .foregroundColor: color,
                        .paragraphStyle: paragraph
                    ])
                }
            }
            x += step
        }
    }
}
