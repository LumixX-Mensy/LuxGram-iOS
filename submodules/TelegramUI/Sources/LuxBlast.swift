import Foundation
import UIKit
import Display
import TelegramCore

/// Another account comes with a blast: a small round stick of dynamite is thrown from where the finger was, goes off the
/// moment it is in the middle, and the old account burns away from there. A picture of the old account lies over the new one and lets all touches through.
final class LuxBlast: UIView {
    private static let boomTime: Double = 0.60
    private static let allTime: Double = 1.76
    // The stick in its own units: half of its width, half of its height, and how much of its round end is seen.
    private static let round: CGFloat = 8.5
    private static let half: CGFloat = 14.0
    private static let end: CGFloat = 3.4
    private static let sparkCount = 34
    private static let puffCount = 8
    private static let trailCount = 9
    private static let rayCount = 256

    private let holder = UIView()
    private let old: UIView
    private let hole = CAShapeLayer()
    private let burnt = CAGradientLayer()
    private let light = CALayer()
    private let flame = CALayer()
    private let flash = CALayer()
    private let ring = CAShapeLayer()
    private let dynamite = CALayer()
    private let hot = CAShapeLayer()
    private let fuseBack = CAShapeLayer()
    private let fuse = CAShapeLayer()
    private let tip = CALayer()
    private let tipSparks = CAShapeLayer()
    private var trail: [CALayer] = []
    private var puffs: [CALayer] = []
    private var sparks: [CALayer] = []

    private let from: CGPoint
    private let center0: CGPoint
    private let fusePoints: [CGPoint]
    private let clouds = LuxBlastClouds()
    private let tones: [UInt32] = LuxBlast.burningTones()
    private var rays = [Double](repeating: 0.0, count: LuxBlast.rayCount)
    private var canvas: CGContext?
    private var canvasStep: Double = 1.0
    private var link: CADisplayLink?
    private var started: Double = 0.0
    private var burst = false
    private var haptic: HapticFeedback?

    /// Call while the old account is still on the screen. Nil when there is nothing to show.
    static func cover(_ container: UIView) -> LuxBlast? {
        guard LuxSettings.current.blast, !UIAccessibility.isReduceMotionEnabled, container.window != nil, container.bounds.width > 0.0 else {
            return nil
        }
        guard let old = container.snapshotView(afterScreenUpdates: false) else {
            return nil
        }
        let blast = LuxBlast(frame: container.bounds, old: old)
        container.addSubview(blast)
        return blast
    }

    private init(frame: CGRect, old: UIView) {
        self.old = old
        let size = frame.size
        // The tab of the settings is the last one, below on the right.
        self.from = CGPoint(x: size.width * 0.84, y: size.height - 56.0)
        self.center0 = CGPoint(x: size.width * 0.5, y: size.height * 0.46)
        self.fusePoints = LuxBlast.fuseLine()

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        self.holder.frame = self.bounds
        self.addSubview(self.holder)
        old.frame = self.holder.bounds
        self.holder.addSubview(old)

        self.burnt.type = .radial
        self.burnt.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.burnt.endPoint = CGPoint(x: 1.0, y: 1.0)
        let dark = UIColor(red: 0.08, green: 0.02, blue: 0.04, alpha: 0.8)
        self.burnt.colors = [dark.cgColor, dark.cgColor, dark.withAlphaComponent(0.0).cgColor]
        self.burnt.opacity = 0.0
        self.holder.layer.addSublayer(self.burnt)
        self.light.frame = self.holder.bounds
        self.light.backgroundColor = UIColor(red: 1.0, green: 0.62, blue: 0.28, alpha: 1.0).cgColor
        self.light.opacity = 0.0
        self.holder.layer.addSublayer(self.light)

        self.flame.frame = self.bounds
        self.flame.contentsGravity = .resize
        self.layer.addSublayer(self.flame)

        let glowImage = LuxBlast.spot([
            (0.0, UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1.0)),
            (0.18, UIColor(red: 1.0, green: 0.82, blue: 0.35, alpha: 0.88)),
            (0.5, UIColor(red: 1.0, green: 0.48, blue: 0.17, alpha: 0.38)),
            (1.0, UIColor(red: 1.0, green: 0.31, blue: 0.17, alpha: 0.0))
        ])
        let smokeImage = LuxBlast.spot([
            (0.0, UIColor(red: 0.55, green: 0.51, blue: 0.60, alpha: 1.0)),
            (0.5, UIColor(red: 0.47, green: 0.43, blue: 0.52, alpha: 0.63)),
            (1.0, UIColor(red: 0.40, green: 0.36, blue: 0.45, alpha: 0.0))
        ])
        for _ in 0 ..< LuxBlast.puffCount {
            let puff = CALayer()
            puff.contents = smokeImage
            puff.opacity = 0.0
            self.layer.addSublayer(puff)
            self.puffs.append(puff)
        }
        self.flash.contents = glowImage
        self.flash.opacity = 0.0
        self.layer.addSublayer(self.flash)
        self.ring.fillColor = nil
        self.ring.strokeColor = UIColor(red: 1.0, green: 0.96, blue: 0.86, alpha: 1.0).cgColor
        self.ring.opacity = 0.0
        self.layer.addSublayer(self.ring)
        for index in 0 ..< LuxBlast.sparkCount {
            let spark = CALayer()
            spark.backgroundColor = LuxBlast.sparkColor(index).cgColor
            spark.opacity = 0.0
            self.layer.addSublayer(spark)
            self.sparks.append(spark)
        }
        for _ in 0 ..< LuxBlast.trailCount {
            let spark = CALayer()
            spark.contents = glowImage
            spark.opacity = 0.0
            self.layer.addSublayer(spark)
            self.trail.append(spark)
        }

        self.setupDynamite(glowImage: glowImage)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    // MARK: - Pictures that are drawn once

    /// The middle of the stick is (32, 56).
    private func setupDynamite(glowImage: CGImage?) {
        let bounds = CGRect(x: 0.0, y: 0.0, width: 64.0, height: 84.0)
        self.dynamite.bounds = bounds
        self.dynamite.anchorPoint = CGPoint(x: 0.5, y: 56.0 / 84.0)
        self.dynamite.opacity = 0.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 5.0
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            context.cgContext.translateBy(x: 32.0, y: 56.0)
            LuxBlast.drawStick(context.cgContext)
        }
        self.dynamite.contents = image.cgImage

        self.hot.frame = bounds.offsetBy(dx: 32.0, dy: 56.0)
        self.hot.path = LuxBlast.tube(from: -LuxBlast.half, to: LuxBlast.half)
        self.hot.fillColor = UIColor(red: 1.0, green: 0.91, blue: 0.69, alpha: 1.0).cgColor
        self.hot.contentsScale = 5.0
        self.hot.opacity = 0.0
        self.dynamite.addSublayer(self.hot)

        let line = UIBezierPath()
        for (index, point) in self.fusePoints.enumerated() {
            if index == 0 {
                line.move(to: point)
            } else {
                line.addLine(to: point)
            }
        }
        let setup = { (layer: CAShapeLayer, color: UIColor, width: CGFloat) in
            layer.frame = bounds
            layer.path = line.cgPath
            layer.fillColor = nil
            layer.strokeColor = color.cgColor
            layer.lineWidth = width
            layer.lineCap = .round
            layer.lineJoin = .round
            layer.contentsScale = 5.0
            self.dynamite.addSublayer(layer)
        }
        setup(self.fuseBack, UIColor(red: 0.23, green: 0.16, blue: 0.13, alpha: 1.0), 3.0)
        setup(self.fuse, UIColor(red: 0.91, green: 0.78, blue: 0.60, alpha: 1.0), 1.6)

        self.tip.contents = glowImage
        self.tip.bounds = CGRect(x: 0.0, y: 0.0, width: 30.0, height: 30.0)
        self.dynamite.addSublayer(self.tip)
        self.tipSparks.fillColor = nil
        self.tipSparks.strokeColor = UIColor(red: 1.0, green: 0.88, blue: 0.55, alpha: 1.0).cgColor
        self.tipSparks.lineWidth = 1.0
        self.tipSparks.lineCap = .round
        self.tipSparks.contentsScale = 5.0
        self.dynamite.addSublayer(self.tipSparks)
        self.layer.addSublayer(self.dynamite)
    }

    /// A part of the round stick from one height to another.
    private static func tube(from top: CGFloat, to bottom: CGFloat) -> CGPath {
        // Half of a circle that is pressed flat, by two curves.
        let kappa: CGFloat = 0.5523
        let r = LuxBlast.round
        let e = LuxBlast.end
        let path = CGMutablePath()
        let arc = { (y: CGFloat, side: CGFloat) in
            let kx: CGFloat = r * kappa
            let ky: CGFloat = e * kappa
            path.addCurve(to: CGPoint(x: 0.0, y: y + e), control1: CGPoint(x: side * r, y: y + ky), control2: CGPoint(x: side * kx, y: y + e))
            path.addCurve(to: CGPoint(x: -side * r, y: y), control1: CGPoint(x: -side * kx, y: y + e), control2: CGPoint(x: -side * r, y: y + ky))
        }
        path.move(to: CGPoint(x: -r, y: top))
        path.addLine(to: CGPoint(x: -r, y: bottom))
        arc(bottom, -1.0)
        path.addLine(to: CGPoint(x: r, y: top))
        arc(top, 1.0)
        path.closeSubpath()
        return path
    }

    private static func drawStick(_ context: CGContext) {
        let r = LuxBlast.round
        let h = LuxBlast.half
        let e = LuxBlast.end
        let paperColors: [CGColor] = [
            UIColor(red: 0.66, green: 0.07, blue: 0.11, alpha: 1.0).cgColor,
            UIColor(red: 1.0, green: 0.38, blue: 0.35, alpha: 1.0).cgColor,
            UIColor(red: 0.88, green: 0.16, blue: 0.19, alpha: 1.0).cgColor,
            UIColor(red: 0.49, green: 0.04, blue: 0.08, alpha: 1.0).cgColor
        ]
        context.saveGState()
        context.addPath(LuxBlast.tube(from: -h, to: h))
        context.clip()
        if let paper = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: paperColors as CFArray, locations: [0.0, 0.28, 0.58, 1.0]) {
            context.drawLinearGradient(paper, start: CGPoint(x: -r, y: 0.0), end: CGPoint(x: r, y: 0.0), options: [])
        }
        context.restoreGState()

        // Two rings around it, its shaded side and a light.
        context.setFillColor(UIColor(red: 1.0, green: 0.79, blue: 0.29, alpha: 1.0).cgColor)
        context.addPath(LuxBlast.tube(from: -h + 5.0, to: -h + 8.0))
        context.addPath(LuxBlast.tube(from: h - 7.0, to: h - 4.0))
        context.fillPath()
        context.setFillColor(UIColor(white: 0.0, alpha: 0.18).cgColor)
        context.fill(CGRect(x: 4.6, y: -h + 2.0, width: r - 4.6, height: 2.0 * h - 1.0))
        context.setFillColor(UIColor(white: 1.0, alpha: 0.4).cgColor)
        context.addPath(UIBezierPath(roundedRect: CGRect(x: -5.2, y: -h + 5.0, width: 2.0, height: 2.0 * h - 6.0), cornerRadius: 1.0).cgPath)
        context.fillPath()

        // The round end with the hole for the fuse.
        context.setFillColor(UIColor(red: 0.97, green: 0.85, blue: 0.69, alpha: 1.0).cgColor)
        context.fillEllipse(in: CGRect(x: -r, y: -h - e, width: r * 2.0, height: e * 2.0))
        context.setFillColor(UIColor(red: 0.29, green: 0.16, blue: 0.13, alpha: 1.0).cgColor)
        context.fillEllipse(in: CGRect(x: -r * 0.58, y: -h - e * 0.58, width: r * 1.16, height: e * 1.16))
    }

    private static func fuseLine() -> [CGPoint] {
        let curve = { (a: CGPoint, b: CGPoint, c: CGPoint, d: CGPoint, t: CGFloat) -> CGPoint in
            let s: CGFloat = 1.0 - t
            let ka: CGFloat = s * s * s
            let kb: CGFloat = 3.0 * s * s * t
            let kc: CGFloat = 3.0 * s * t * t
            let kd: CGFloat = t * t * t
            let x: CGFloat = a.x * ka + b.x * kb + c.x * kc + d.x * kd
            let y: CGFloat = a.y * ka + b.y * kb + c.y * kc + d.y * kd
            return CGPoint(x: x + 32.0, y: y + 56.0)
        }
        let start = CGPoint(x: 0.0, y: -14.0)
        let middle = CGPoint(x: 9.0, y: -28.0)
        let end = CGPoint(x: 19.0, y: -31.0)
        var result: [CGPoint] = []
        for index in 0 ... 12 {
            result.append(curve(start, CGPoint(x: 0.0, y: -25.0), CGPoint(x: 8.0, y: -20.0), middle, CGFloat(index) / 12.0))
        }
        for index in 1 ... 12 {
            result.append(curve(middle, CGPoint(x: 10.0, y: -34.0), CGPoint(x: 16.0, y: -35.0), end, CGFloat(index) / 12.0))
        }
        return result
    }

    private static func spot(_ stops: [(CGFloat, UIColor)]) -> CGImage? {
        let side: CGFloat = 128.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let colors: [CGColor] = stops.map { $0.1.cgColor }
        let locations: [CGFloat] = stops.map { $0.0 }
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations) {
                let middle = CGPoint(x: side / 2.0, y: side / 2.0)
                context.cgContext.drawRadialGradient(gradient, startCenter: middle, startRadius: 0.0, endCenter: middle, endRadius: side / 2.0, options: [])
            }
        }
        return image.cgImage
    }

    private static func sparkColor(_ index: Int) -> UIColor {
        switch index % 5 {
        case 0:
            return UIColor(red: 1.0, green: 0.95, blue: 0.77, alpha: 1.0)
        case 1:
            return UIColor(red: 1.0, green: 0.76, blue: 0.24, alpha: 1.0)
        case 2:
            return UIColor(red: 1.0, green: 0.54, blue: 0.17, alpha: 1.0)
        case 3:
            return UIColor(red: 1.0, green: 0.31, blue: 0.48, alpha: 1.0)
        default:
            return UIColor(red: 0.69, green: 0.42, blue: 1.0, alpha: 1.0)
        }
    }

    /// From the smoke to the heart of the fire: violet, pink, orange, yellow, white.
    private static func burningTones() -> [UInt32] {
        let steps: [(Double, Double, [Double])] = [
            (0.05, 0.34, [0.96, 0.22, 0.44]),
            (0.30, 0.56, [1.0, 0.55, 0.12]),
            (0.54, 0.78, [1.0, 0.86, 0.36]),
            (0.76, 1.0, [1.0, 0.99, 0.92])
        ]
        var result: [UInt32] = []
        result.reserveCapacity(256)
        for index in 0 ..< 256 {
            let t = Double(index) / 255.0
            var color: [Double] = [0.34, 0.12, 0.66]
            for step in steps {
                let part = luxBlastSmooth(step.0, step.1, t)
                for channel in 0 ..< 3 {
                    color[channel] += (step.2[channel] - color[channel]) * part
                }
            }
            let shown = 255.0 * luxBlastSmooth(0.06, 0.42, t)
            let alpha = UInt32(shown)
            let red = UInt32(color[0] * shown)
            let green = UInt32(color[1] * shown)
            let blue = UInt32(color[2] * shown)
            result.append((alpha << 24) | (red << 16) | (green << 8) | blue)
        }
        return result
    }

    // MARK: - Time

    /// Call when the new account is on the screen under this view.
    func start() {
        self.superview?.bringSubviewToFront(self)
        self.haptic = HapticFeedback()
        self.haptic?.prepareImpact(.medium)
        self.update(at: 0.0)

        let link = CADisplayLink(target: LuxBlastTarget(self), selector: #selector(LuxBlastTarget.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30.0, maximum: 60.0, preferred: 60.0)
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    fileprivate func tick(_ link: CADisplayLink) {
        if self.started == 0.0 {
            self.started = link.timestamp
        }
        let at = link.timestamp - self.started
        if at >= LuxBlast.allTime || self.window == nil {
            self.link?.invalidate()
            self.link = nil
            self.removeFromSuperview()
            return
        }
        if !self.burst && at >= LuxBlast.boomTime {
            self.burst = true
            self.haptic?.impact(.medium)
        }
        self.update(at: at)
    }

    /// Always the same for a number, but not in a row.
    private static func scattered(_ index: Int, _ step: Double) -> Double {
        let value: Double = Double(index) * step
        return value.truncatingRemainder(dividingBy: 1.0)
    }

    private func update(at: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if at < LuxBlast.boomTime {
            self.updateThrown(at: at)
        } else {
            self.dynamite.opacity = 0.0
            for spark in self.trail {
                spark.opacity = 0.0
            }
            self.updateBlast(since: at - LuxBlast.boomTime)
        }
        CATransaction.commit()
    }

    // MARK: - The dynamite

    private func place(_ fly: Double) -> CGPoint {
        let bow: Double = Double(self.bounds.height) * 0.52 * fly * (1.0 - fly)
        let x: Double = luxBlastMix(Double(self.from.x), Double(self.center0.x), fly)
        let y: Double = luxBlastMix(Double(self.from.y), Double(self.center0.y), fly)
        return CGPoint(x: x, y: y - bow)
    }

    /// It flies in a bow, turns over and goes off the moment it is in the middle.
    private func updateThrown(at: Double) {
        let fly: Double = luxBlastPart(at / LuxBlast.boomTime)
        let glowing: Double = luxBlastPart((fly - 0.78) / 0.22)
        for index in 0 ..< self.trail.count {
            let spark = self.trail[index]
            let number = Double(index + 1)
            let then: Double = fly - number * 0.045
            if then <= 0.0 {
                spark.opacity = 0.0
                continue
            }
            let point = self.place(then)
            let aside: Double = 8.0 * (LuxBlast.scattered(index + 1, 0.618) - 0.5)
            let radius: Double = 9.0 - number * 0.7
            spark.bounds = CGRect(x: 0.0, y: 0.0, width: radius * 2.0, height: radius * 2.0)
            spark.position = CGPoint(x: Double(point.x) + aside, y: Double(point.y) + number * 1.8)
            spark.opacity = Float(0.6 * (1.0 - number / 10.0))
        }

        let grown: Double = luxBlastMix(0.6, 1.0, 1.0 - (1.0 - fly) * (1.0 - fly))
        let nearer: Double = 1.0 + 0.18 * sin(fly * .pi)
        let swollen: Double = 1.0 + 0.22 * glowing * glowing
        let scale: Double = 1.35 * grown * nearer * swollen
        let angle: Double = luxBlastMix(-620.0, -20.0, fly) * .pi / 180.0
        self.dynamite.opacity = at > 0.0 ? 1.0 : 0.0
        self.dynamite.position = self.place(fly)
        let turned = CATransform3DMakeRotation(CGFloat(angle), 0.0, 0.0, 1.0)
        self.dynamite.transform = CATransform3DScale(turned, CGFloat(scale), CGFloat(scale), 1.0)
        self.hot.opacity = Float(0.75 * glowing)

        let left: Double = luxBlastPart(1.0 - 0.94 * fly)
        self.fuseBack.strokeEnd = CGFloat(left)
        self.fuse.strokeEnd = CGFloat(left)
        let end = self.fusePoint(left)
        self.tip.position = end
        let live: Double = (0.85 + 0.15 * sin(at * 90.0)) * (1.0 + 0.55 * glowing)
        self.tip.transform = CATransform3DMakeScale(CGFloat(live), CGFloat(live), 1.0)
        let rays = UIBezierPath()
        let moment = Int(at / 0.034) * 7
        for index in 0 ..< 7 {
            let turn: Double = LuxBlast.scattered(moment + index, 0.618034) * 2.0 * .pi
            let reach: Double = 5.0 + 9.0 * LuxBlast.scattered(moment + index, 0.754878)
            let dx: Double = cos(turn) * reach
            let dy: Double = sin(turn) * reach
            rays.move(to: CGPoint(x: Double(end.x) + dx * 0.45, y: Double(end.y) + dy * 0.45))
            rays.addLine(to: CGPoint(x: Double(end.x) + dx, y: Double(end.y) + dy))
        }
        self.tipSparks.path = rays.cgPath
    }

    /// Where the line ends when only this part of its length is drawn.
    private func fusePoint(_ part: Double) -> CGPoint {
        var lengths: [Double] = []
        var whole: Double = 0.0
        for index in 1 ..< self.fusePoints.count {
            let dx = Double(self.fusePoints[index].x - self.fusePoints[index - 1].x)
            let dy = Double(self.fusePoints[index].y - self.fusePoints[index - 1].y)
            let length: Double = sqrt(dx * dx + dy * dy)
            lengths.append(length)
            whole += length
        }
        var rest: Double = whole * part
        for index in 0 ..< lengths.count {
            if rest <= lengths[index] {
                let share: Double = lengths[index] > 0.0 ? rest / lengths[index] : 0.0
                let a = self.fusePoints[index]
                let b = self.fusePoints[index + 1]
                return CGPoint(x: luxBlastMix(Double(a.x), Double(b.x), share), y: luxBlastMix(Double(a.y), Double(b.y), share))
            }
            rest -= lengths[index]
        }
        return self.fusePoints[self.fusePoints.count - 1]
    }

    // MARK: - The blast

    private func updateBlast(since: Double) {
        let width = Double(self.bounds.width)
        let height = Double(self.bounds.height)
        let x = Double(self.center0.x)
        let y = Double(self.center0.y)
        let q: Double = luxBlastPart(since / (LuxBlast.allTime - LuxBlast.boomTime))
        let rest: Double = 1.0 - q
        let k: Double = 1.0 - pow(rest, 2.2)
        let heat: Double = luxBlastPart(rest * 1.25)
        let farX: Double = max(x, width - x)
        let farY: Double = max(y, height - y)
        let far: Double = sqrt(farX * farX + farY * farY) * 1.24
        let radius: Double = luxBlastMix(16.0, far, k)
        let flameWidth: Double = luxBlastMix(26.0, 64.0, k)

        self.countRays(radius: radius, rough: luxBlastMix(0.42, 0.20, k), time: since)
        let around = UIBezierPath(rect: self.bounds)
        let turn: Double = 2.0 * .pi / Double(LuxBlast.rayCount)
        for index in 0 ..< LuxBlast.rayCount {
            let angle: Double = turn * Double(index)
            let point = CGPoint(x: x + cos(angle) * self.rays[index], y: y + sin(angle) * self.rays[index])
            if index == 0 {
                around.move(to: point)
            } else {
                around.addLine(to: point)
            }
        }
        around.close()
        if self.holder.layer.mask == nil {
            self.hole.frame = self.holder.bounds
            self.hole.fillRule = .evenOdd
            self.holder.layer.mask = self.hole
        }
        self.hole.path = around.cgPath

        // The old account trembles, gets light from the fire and burns to black near it.
        let tremble: Double = 7.0 * pow(rest, 4.0)
        self.old.frame = self.holder.bounds.offsetBy(dx: CGFloat(sin(since * 71.0) * tremble), dy: CGFloat(cos(since * 83.0) * tremble))
        let end: Double = radius + luxBlastMix(40.0, 110.0, k)
        self.burnt.frame = CGRect(x: x - end, y: y - end, width: end * 2.0, height: end * 2.0)
        let inner: Double = min(0.98, radius * 0.85 / end)
        self.burnt.locations = [0.0, NSNumber(value: inner), 1.0]
        self.burnt.opacity = Float(heat)
        self.light.opacity = Float(0.5 * exp(-since / 0.17))

        self.drawFire(flame: flameWidth, heat: heat, fire: 1.15 * exp(-since / 0.23), time: since)
        self.updateFlash(since: since, side: max(width, height), width: width)
        self.updateSmoke(since: since)
        self.updateSparks(since: since)
    }

    private func countRays(radius: Double, rough: Double, time: Double) {
        let turn: Double = 2.0 * .pi / Double(LuxBlast.rayCount)
        for index in 0 ..< LuxBlast.rayCount {
            let angle: Double = turn * Double(index)
            let u: Double = cos(angle) * 3.1 + 20.0 + time * 1.1
            let v: Double = sin(angle) * 3.1 + 30.0 - time * 0.8
            let tongue: Double = self.clouds.soft(u, v) - 0.5
            self.rays[index] = radius * (1.0 + rough * tongue * 1.7)
        }
    }

    /// The fire is drawn point by point in a small picture that is shown over the whole screen.
    private func drawFire(flame: Double, heat: Double, fire: Double, time: Double) {
        if self.canvas == nil {
            let area = Double(self.bounds.width * self.bounds.height)
            self.canvasStep = max(1.0, sqrt(area / 18000.0))
            let columns = Int(ceil(Double(self.bounds.width) / self.canvasStep))
            let rows = Int(ceil(Double(self.bounds.height) / self.canvasStep))
            let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            self.canvas = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
            self.flame.frame = CGRect(x: 0.0, y: 0.0, width: Double(columns) * self.canvasStep, height: Double(rows) * self.canvasStep)
        }
        guard let canvas = self.canvas, let data = canvas.data else {
            return
        }
        let columns = canvas.width
        let rows = canvas.height
        let points = data.bindMemory(to: UInt32.self, capacity: columns * rows)
        let step = self.canvasStep
        let x0 = Double(self.center0.x)
        let y0 = Double(self.center0.y)
        let grain: Double = 1.0 / (flame * 1.7)
        let drift: Double = time * 5.0
        let turns: Double = Double(LuxBlast.rayCount) / (2.0 * .pi)
        self.tones.withUnsafeBufferPointer { (tones: UnsafeBufferPointer<UInt32>) -> Void in
            self.rays.withUnsafeBufferPointer { (rays: UnsafeBufferPointer<Double>) -> Void in
                for row in 0 ..< rows {
                    let dy: Double = (Double(row) + 0.5) * step - y0
                    for column in 0 ..< columns {
                        let dx: Double = (Double(column) + 0.5) * step - x0
                        let d: Double = max(0.001, sqrt(dx * dx + dy * dy))
                        let ray = (Int(atan2(dy, dx) * turns) + LuxBlast.rayCount) % LuxBlast.rayCount
                        let edge: Double = d - rays[ray]
                        let index = row * columns + column
                        if edge > flame * 1.4 || (edge < -flame * 3.2 && fire < 0.03) {
                            points[index] = 0
                            continue
                        }
                        let u: Double = dx * grain - dx / d * drift + 60.0
                        let v: Double = dy * grain - dy / d * drift + 60.0
                        let cloud: Double = self.clouds.soft(u, v)
                        let away: Double = edge > 0.0 ? edge / (flame * 0.45) : -edge / (flame * 1.2)
                        let ring: Double = heat * exp(-away * away) * (0.55 + 0.75 * cloud)
                        let deep: Double = luxBlastPart(-edge / (flame * 0.5))
                        let ball: Double = fire * deep * (0.35 + 1.05 * cloud)
                        points[index] = tones[Int(255.0 * luxBlastPart(max(ring, ball)))]
                    }
                }
            }
        }
        self.flame.contents = canvas.makeImage()
    }

    private func updateFlash(since: Double, side: Double, width: Double) {
        let q: Double = luxBlastPart(since / 0.26)
        let rest: Double = (1.0 - q) * (1.0 - q)
        let radius: Double = luxBlastMix(90.0, side * 0.62, 1.0 - rest)
        self.flash.bounds = CGRect(x: 0.0, y: 0.0, width: radius * 2.0, height: radius * 2.0)
        self.flash.position = self.center0
        self.flash.opacity = Float(rest)

        // The wave of the air runs ahead of the fire.
        let ring: Double = luxBlastPart(since / 0.42)
        let ringRest: Double = (1.0 - ring) * (1.0 - ring)
        let ringRadius: Double = luxBlastMix(30.0, width * 0.95, 1.0 - ringRest)
        self.ring.path = UIBezierPath(ovalIn: CGRect(x: Double(self.center0.x) - ringRadius, y: Double(self.center0.y) - ringRadius, width: ringRadius * 2.0, height: ringRadius * 2.0)).cgPath
        self.ring.lineWidth = CGFloat(luxBlastMix(7.0, 1.0, ring))
        self.ring.opacity = Float(0.56 * ringRest)
    }

    private func updateSmoke(since: Double) {
        let q: Double = luxBlastPart((since - 0.06) / 1.0)
        let rest: Double = 1.0 - q
        let way: Double = 1.0 - rest * rest * rest
        for index in 0 ..< self.puffs.count {
            let one: Double = LuxBlast.scattered(index + 1, 0.618034)
            let two: Double = LuxBlast.scattered(index + 1, 0.754878)
            let angle: Double = (Double(index) + one * 0.7) * 2.0 * .pi / Double(self.puffs.count)
            let reach: Double = (30.0 + 95.0 * two) * way
            let radius: Double = (26.0 + 26.0 * one) * (0.5 + way)
            let puff = self.puffs[index]
            puff.bounds = CGRect(x: 0.0, y: 0.0, width: radius * 2.0, height: radius * 2.0)
            puff.position = CGPoint(x: Double(self.center0.x) + cos(angle) * reach, y: Double(self.center0.y) + sin(angle) * reach - 46.0 * q)
            puff.opacity = Float(0.34 * rest * luxBlastPart(q * 7.0))
        }
    }

    private func updateSparks(since: Double) {
        let place = { (angle: Double, reach: Double, when: Double) -> CGPoint in
            let left: Double = 1.0 - when
            let way: Double = 1.0 - left * left * left
            let x: Double = Double(self.center0.x) + cos(angle) * reach * way
            let y: Double = Double(self.center0.y) + sin(angle) * reach * way + 120.0 * when * when
            return CGPoint(x: x, y: y)
        }
        for index in 0 ..< self.sparks.count {
            let spark = self.sparks[index]
            let one: Double = LuxBlast.scattered(index + 1, 0.618034)
            let two: Double = LuxBlast.scattered(index + 1, 0.754878)
            let q: Double = since / (0.52 + 0.56 * two)
            if q <= 0.0 || q >= 1.0 {
                spark.opacity = 0.0
                continue
            }
            let angle: Double = (Double(index) + one * 0.9) * 2.0 * .pi / Double(self.sparks.count)
            let reach: Double = 90.0 + 210.0 * one
            let head = place(angle, reach, q)
            let tail = place(angle, reach, max(0.0, q - 0.055 * (1.0 - q)))
            let dx = Double(head.x - tail.x)
            let dy = Double(head.y - tail.y)
            let thick: Double = (1.4 + 2.2 * two) * (1.0 - q * 0.6)
            let length: Double = sqrt(dx * dx + dy * dy) + thick
            spark.bounds = CGRect(x: 0.0, y: 0.0, width: length, height: thick)
            spark.cornerRadius = CGFloat(thick / 2.0)
            spark.position = CGPoint(x: (head.x + tail.x) / 2.0, y: (head.y + tail.y) / 2.0)
            spark.transform = CATransform3DMakeRotation(CGFloat(atan2(dy, dx)), 0.0, 0.0, 1.0)
            spark.opacity = Float(luxBlastPart((1.0 - q) * 1.8))
        }
    }
}

private func luxBlastPart(_ value: Double) -> Double {
    return max(0.0, min(1.0, value))
}

private func luxBlastMix(_ from: Double, _ to: Double, _ part: Double) -> Double {
    return from + (to - from) * part
}

private func luxBlastSmooth(_ from: Double, _ to: Double, _ value: Double) -> Double {
    let t: Double = luxBlastPart((value - from) / (to - from))
    return t * t * (3.0 - 2.0 * t)
}

/// Clouds that repeat without a seam, counted once for a blast.
private final class LuxBlastClouds {
    private static let side = 128
    private static let cell = 8

    private let values: [Float]

    init() {
        let side = LuxBlastClouds.side
        let dot = { (x: Int, y: Int, seed: Int) -> Double in
            var hash: UInt32 = UInt32(x) &* 374761393
            hash = hash &+ UInt32(y) &* 668265263
            hash = hash &+ UInt32(seed) &* 2147483647
            hash = (hash ^ (hash >> 13)) &* 1274126177
            hash = (hash ^ (hash >> 16)) & 0xffff
            return Double(hash) / 65535.0
        }
        let noise = { (x: Int, y: Int, cell: Int) -> Double in
            let cells = side / cell
            let i = x / cell
            let j = y / cell
            let u: Double = luxBlastSmooth(0.0, 1.0, Double(x % cell) / Double(cell))
            let v: Double = luxBlastSmooth(0.0, 1.0, Double(y % cell) / Double(cell))
            let nextI = (i + 1) % cells
            let nextJ = (j + 1) % cells
            let top: Double = luxBlastMix(dot(i, j, cell), dot(nextI, j, cell), u)
            let bottom: Double = luxBlastMix(dot(i, nextJ, cell), dot(nextI, nextJ, cell), u)
            return luxBlastMix(top, bottom, v)
        }
        var values: [Float] = []
        values.reserveCapacity(side * side)
        for y in 0 ..< side {
            for x in 0 ..< side {
                let large: Double = noise(x, y, 8) * 0.55
                let middle: Double = noise(x, y, 4) * 0.30
                let small: Double = noise(x, y, 2) * 0.15
                values.append(Float(large + middle + small))
            }
        }
        self.values = values
    }

    @inline(__always)
    func at(_ x: Double, _ y: Double) -> Double {
        let mask = LuxBlastClouds.side - 1
        let column = Int(floor(x * Double(LuxBlastClouds.cell))) & mask
        let row = Int(floor(y * Double(LuxBlastClouds.cell))) & mask
        return Double(self.values[row * LuxBlastClouds.side + column])
    }

    /// Between the points of the picture, for a line that must not go in steps.
    func soft(_ x: Double, _ y: Double) -> Double {
        let step: Double = 1.0 / Double(LuxBlastClouds.cell)
        let u: Double = x * Double(LuxBlastClouds.cell)
        let v: Double = y * Double(LuxBlastClouds.cell)
        let a: Double = u - floor(u)
        let b: Double = v - floor(v)
        let top: Double = luxBlastMix(self.at(x, y), self.at(x + step, y), a)
        let bottom: Double = luxBlastMix(self.at(x, y + step), self.at(x + step, y + step), a)
        return luxBlastMix(top, bottom, b)
    }
}

/// A display link keeps its target: the blast has to go away by itself.
private final class LuxBlastTarget: NSObject {
    private weak var blast: LuxBlast?

    init(_ blast: LuxBlast) {
        self.blast = blast

        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        if let blast = self.blast {
            blast.tick(link)
        } else {
            link.invalidate()
        }
    }
}
