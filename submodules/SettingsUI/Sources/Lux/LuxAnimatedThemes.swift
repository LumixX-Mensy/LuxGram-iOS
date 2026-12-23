import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore

public func luxInstallAnimatedTheme(in window: UIWindow) {
    let view = LuxAnimatedThemeView(frame: window.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.layer.zPosition = 9999.0
    window.addSubview(view)
}

private final class LuxAnimatedThemeView: UIView {
    private var settingsDisposable: Disposable?
    private var currentTheme: Int32 = 0
    private var displayLink: CADisplayLink?
    private var particles: [Particle] = []
    private var time: Double = 0.0
    private var lastTimestamp: Double = 0.0

    private struct Particle {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var radius: CGFloat
        var alpha: CGFloat
        var hue: CGFloat
        var phase: CGFloat
        var lifetime: CGFloat
        var age: CGFloat = 0.0
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.backgroundColor = nil
        self.isOpaque = false
        self.isHidden = true

        self.settingsDisposable = (LuxSettingsStore.shared.signal
        |> map { $0.animatedTheme }
        |> distinctUntilChanged
        |> deliverOnMainQueue).startStrict(next: { [weak self] theme in
            self?.applyTheme(theme)
        })
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        self.settingsDisposable?.dispose()
        self.displayLink?.invalidate()
    }

    private func applyTheme(_ theme: Int32) {
        self.currentTheme = theme
        if theme == 0 {
            self.isHidden = true
            self.displayLink?.invalidate()
            self.displayLink = nil
            self.particles = []
        } else {
            self.isHidden = false
            self.particles = self.generateParticles(theme: theme)
            self.time = 0.0
            self.lastTimestamp = 0.0
            if self.displayLink == nil {
                let link = CADisplayLink(target: self, selector: #selector(self.tick))
                link.add(to: .main, forMode: .common)
                self.displayLink = link
            }
        }
    }

    private func generateParticles(theme: Int32) -> [Particle] {
        let size = self.bounds.size
        guard size.width > 0 else { return [] }
        var particles: [Particle] = []
        let count: Int
        switch theme {
        case 1: count = 24  // aurora
        case 2: count = 30  // neon pulse
        case 3: count = 20  // ocean wave
        case 4: count = 50  // fireflies
        case 5: count = 60  // stardust
        case 6: count = 35  // cherry blossom
        case 7: count = 40  // cyber grid
        default: count = 30
        }
        for _ in 0 ..< count {
            let p = Particle(
                x: CGFloat.random(in: 0 ..< size.width),
                y: CGFloat.random(in: 0 ..< size.height),
                vx: CGFloat.random(in: -20 ... 20),
                vy: CGFloat.random(in: -15 ... 15),
                radius: CGFloat.random(in: 2 ... 8),
                alpha: CGFloat.random(in: 0.15 ... 0.6),
                hue: CGFloat.random(in: 0 ... 1),
                phase: CGFloat.random(in: 0 ... .pi * 2),
                lifetime: CGFloat.random(in: 4 ... 12)
            )
            particles.append(p)
        }
        return particles
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt: CGFloat
        if self.lastTimestamp > 0 {
            dt = CGFloat(min(0.05, now - self.lastTimestamp))
        } else {
            dt = 1.0 / 60.0
        }
        self.lastTimestamp = now
        self.time += Double(dt)

        let size = self.bounds.size
        guard size.width > 0 else { return }

        for i in self.particles.indices {
            self.particles[i].x += self.particles[i].vx * dt
            self.particles[i].y += self.particles[i].vy * dt
            self.particles[i].age += dt

            if self.particles[i].x < -20 { self.particles[i].x = size.width + 20 }
            if self.particles[i].x > size.width + 20 { self.particles[i].x = -20 }
            if self.particles[i].y < -20 { self.particles[i].y = size.height + 20 }
            if self.particles[i].y > size.height + 20 { self.particles[i].y = -20 }

            if self.particles[i].age > self.particles[i].lifetime {
                self.particles[i].age = 0
                self.particles[i].x = CGFloat.random(in: 0 ..< size.width)
                self.particles[i].y = CGFloat.random(in: 0 ..< size.height)
            }
        }
        self.setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), self.currentTheme > 0 else { return }
        let t = CGFloat(self.time)

        switch self.currentTheme {
        case 1: drawAurora(ctx: ctx, rect: rect, t: t)
        case 2: drawNeonPulse(ctx: ctx, rect: rect, t: t)
        case 3: drawOceanWave(ctx: ctx, rect: rect, t: t)
        case 4: drawFireflies(ctx: ctx, rect: rect, t: t)
        case 5: drawStardust(ctx: ctx, rect: rect, t: t)
        case 6: drawCherryBlossom(ctx: ctx, rect: rect, t: t)
        case 7: drawCyberGrid(ctx: ctx, rect: rect, t: t)
        default: break
        }
    }

    // MARK: - Aurora Borealis

    private func drawAurora(ctx: CGContext, rect: CGRect, t: CGFloat) {
        let w = rect.width, h = rect.height
        for i in 0 ..< 5 {
            let fi = CGFloat(i)
            let y = h * (0.15 + fi * 0.12) + sin(t * 0.3 + fi) * h * 0.06
            let alpha = 0.08 + 0.04 * sin(t * 0.5 + fi * 1.3)
            let hue = (0.3 + fi * 0.08 + t * 0.02).truncatingRemainder(dividingBy: 1.0)
            ctx.setFillColor(UIColor(hue: hue, saturation: 0.7, brightness: 0.9, alpha: alpha).cgColor)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -20, y: y + 60))
            for x in stride(from: CGFloat(0), through: w + 20, by: 4) {
                let wave = sin(x * 0.008 + t * 0.4 + fi * 0.7) * 30 + cos(x * 0.012 + t * 0.25) * 20
                path.addLine(to: CGPoint(x: x, y: y + wave))
            }
            path.addLine(to: CGPoint(x: w + 20, y: y + 80))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    // MARK: - Neon Pulse

    private func drawNeonPulse(ctx: CGContext, rect: CGRect, t: CGFloat) {
        for p in self.particles {
            let pulse = 0.5 + 0.5 * sin(t * 3.0 + p.phase)
            let r = p.radius * (1.0 + pulse * 0.8)
            let a = p.alpha * (0.4 + pulse * 0.6)
            let fadeIn = min(1.0, p.age / 0.5)
            let fadeOut = min(1.0, (p.lifetime - p.age) / 0.5)
            let fade = fadeIn * fadeOut
            let hue = (p.hue + t * 0.05).truncatingRemainder(dividingBy: 1.0)
            let color = UIColor(hue: hue, saturation: 1.0, brightness: 1.0, alpha: a * fade)
            let center = CGPoint(x: p.x, y: p.y)
            let colors = [color.cgColor, color.withAlphaComponent(0).cgColor]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: r * 3, options: [])
            }
        }
    }

    // MARK: - Ocean Wave

    private func drawOceanWave(ctx: CGContext, rect: CGRect, t: CGFloat) {
        let w = rect.width, h = rect.height
        for layer in 0 ..< 4 {
            let fl = CGFloat(layer)
            let baseY = h * (0.55 + fl * 0.1)
            let alpha: CGFloat = 0.06 - fl * 0.012
            let speed = 0.6 + fl * 0.15
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -10, y: h))
            for x in stride(from: CGFloat(-10), through: w + 10, by: 3) {
                let y = baseY + sin(x * 0.015 + t * speed) * 15 + cos(x * 0.025 + t * speed * 0.7 + fl) * 10
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.addLine(to: CGPoint(x: w + 10, y: h))
            path.closeSubpath()
            ctx.setFillColor(UIColor(hue: 0.55 + fl * 0.03, saturation: 0.6, brightness: 0.8, alpha: alpha).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    // MARK: - Fireflies

    private func drawFireflies(ctx: CGContext, rect: CGRect, t: CGFloat) {
        for p in self.particles {
            let blink = max(0, sin(t * 2.5 + p.phase))
            let a = p.alpha * blink * 0.8
            let fadeIn = min(1.0, p.age / 1.0)
            let fadeOut = min(1.0, (p.lifetime - p.age) / 1.0)
            let fade = fadeIn * fadeOut
            guard a * fade > 0.01 else { continue }
            let warmHue = CGFloat.random(in: 0.1 ... 0.18)
            let color = UIColor(hue: warmHue, saturation: 0.9, brightness: 1.0, alpha: a * fade)
            let center = CGPoint(x: p.x + sin(t + p.phase) * 8, y: p.y + cos(t * 0.7 + p.phase) * 6)
            let r = p.radius * (1.0 + blink * 0.5)
            let colors = [color.cgColor, color.withAlphaComponent(0).cgColor]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: r * 4, options: [])
            }
        }
    }

    // MARK: - Stardust

    private func drawStardust(ctx: CGContext, rect: CGRect, t: CGFloat) {
        for p in self.particles {
            let twinkle = 0.3 + 0.7 * abs(sin(t * 1.5 + p.phase))
            let a = p.alpha * twinkle * 0.5
            let fadeIn = min(1.0, p.age / 0.3)
            let fadeOut = min(1.0, (p.lifetime - p.age) / 0.3)
            let fade = fadeIn * fadeOut
            guard a * fade > 0.01 else { continue }
            let color = UIColor(white: 1.0, alpha: a * fade)
            let r = p.radius * 0.6
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))

            let sparkLen = r * 2.5 * twinkle
            ctx.setStrokeColor(UIColor(white: 1.0, alpha: a * fade * 0.5).cgColor)
            ctx.setLineWidth(0.5)
            ctx.move(to: CGPoint(x: p.x - sparkLen, y: p.y))
            ctx.addLine(to: CGPoint(x: p.x + sparkLen, y: p.y))
            ctx.move(to: CGPoint(x: p.x, y: p.y - sparkLen))
            ctx.addLine(to: CGPoint(x: p.x, y: p.y + sparkLen))
            ctx.strokePath()
        }
    }

    // MARK: - Cherry Blossom

    private func drawCherryBlossom(ctx: CGContext, rect: CGRect, t: CGFloat) {
        for p in self.particles {
            let fadeIn = min(1.0, p.age / 1.0)
            let fadeOut = min(1.0, (p.lifetime - p.age) / 2.0)
            let fade = fadeIn * fadeOut
            let a = p.alpha * 0.5 * fade
            guard a > 0.01 else { continue }

            let wobbleX = sin(t * 0.8 + p.phase) * 12
            let wobbleY = cos(t * 0.6 + p.phase * 1.3) * 5
            let cx = p.x + wobbleX
            let cy = p.y + wobbleY
            let angle = t * 0.4 + p.phase

            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: angle)

            let r = p.radius * 1.2
            for petal in 0 ..< 5 {
                let pa = CGFloat(petal) * .pi * 2.0 / 5.0
                let px = cos(pa) * r * 1.5
                let py = sin(pa) * r * 1.5
                let hue: CGFloat = CGFloat.random(in: 0.93 ... 0.97)
                ctx.setFillColor(UIColor(hue: hue, saturation: 0.4, brightness: 1.0, alpha: a).cgColor)
                ctx.fillEllipse(in: CGRect(x: px - r * 0.6, y: py - r * 0.4, width: r * 1.2, height: r * 0.8))
            }
            ctx.setFillColor(UIColor(hue: 0.1, saturation: 0.8, brightness: 1.0, alpha: a * 0.7).cgColor)
            ctx.fillEllipse(in: CGRect(x: -r * 0.3, y: -r * 0.3, width: r * 0.6, height: r * 0.6))

            ctx.restoreGState()
        }
    }

    // MARK: - Cyber Grid

    private func drawCyberGrid(ctx: CGContext, rect: CGRect, t: CGFloat) {
        let w = rect.width, h = rect.height
        let spacing: CGFloat = 40.0
        let pulse = 0.3 + 0.3 * sin(t * 0.8)

        ctx.setStrokeColor(UIColor(hue: 0.55, saturation: 1.0, brightness: 1.0, alpha: 0.04 + pulse * 0.03).cgColor)
        ctx.setLineWidth(0.5)

        let offsetX = (t * 15).truncatingRemainder(dividingBy: spacing)
        let offsetY = (t * 10).truncatingRemainder(dividingBy: spacing)

        var x = -spacing + offsetX
        while x < w + spacing {
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x, y: h))
            x += spacing
        }
        var y = -spacing + offsetY
        while y < h + spacing {
            ctx.move(to: CGPoint(x: 0, y: y))
            ctx.addLine(to: CGPoint(x: w, y: y))
            y += spacing
        }
        ctx.strokePath()

        for p in self.particles {
            let scanPulse = max(0, sin(t * 2.0 + p.phase))
            let a = 0.15 * scanPulse
            guard a > 0.01 else { continue }
            let color = UIColor(hue: 0.5 + 0.15 * sin(t + p.phase), saturation: 1.0, brightness: 1.0, alpha: a)
            let center = CGPoint(x: p.x, y: p.y)
            let r = p.radius * 2.5
            let colors = [color.cgColor, color.withAlphaComponent(0).cgColor]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: r, options: [])
            }
        }
    }
}
