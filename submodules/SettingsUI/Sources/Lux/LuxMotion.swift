import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData

/// The moving backgrounds, their numbers are the values of `LuxSettings.motion`.
enum LuxMotion: Int32, CaseIterable {
    case off = 0
    case aurora = 1
    case neon = 2
    case ocean = 3
    case fireflies = 4
    case stardust = 5
    case sakura = 6
    case grid = 7

    func title(_ strings: PresentationStrings) -> String {
        switch self {
        case .off:
            return luxString(strings, en: "Off", ru: "Выключены")
        case .aurora:
            return luxString(strings, en: "Northern lights", ru: "Северное сияние")
        case .neon:
            return luxString(strings, en: "Neon pulse", ru: "Неоновый пульс")
        case .ocean:
            return luxString(strings, en: "Ocean", ru: "Океан")
        case .fireflies:
            return luxString(strings, en: "Fireflies", ru: "Светлячки")
        case .stardust:
            return luxString(strings, en: "Stardust", ru: "Звёздная пыль")
        case .sakura:
            return luxString(strings, en: "Sakura", ru: "Сакура")
        case .grid:
            return luxString(strings, en: "Cyber grid", ru: "Кибер-сетка")
        }
    }
}

/// Puts the moving background over everything the window shows, below the snow.
public func luxInstallMotion(in window: UIWindow) {
    let view = LuxMotionView(frame: window.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.layer.zPosition = 9990.0
    window.addSubview(view)
    window.addGestureRecognizer(LuxTouchWatcher(touched: { [weak view] in
        view?.wake()
    }))
}

/// Everything here is drawn by the system itself, the app only says once how it moves. Without a touch for a while it fades
/// away and stands still, and in the low power mode it is not there at all.
private final class LuxMotionView: UIView {
    private static let restAfter: Double = 45.0

    private var settingsDisposable: Disposable?
    private var restTimer: Foundation.Timer?
    private var chosen: LuxMotion = .off
    private var shown: LuxMotion = .off
    private var preparedSize = CGSize()
    private var content: CALayer?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.backgroundColor = nil
        self.clipsToBounds = true
        self.isHidden = true

        self.settingsDisposable = (LuxSettingsStore.shared.signal
        |> map { settings -> LuxMotion in
            return LuxMotion(rawValue: settings.motion) ?? .off
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            self.chosen = value
            self.refresh()
        })
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(self.conditionsChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(self.leftApp), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.settingsDisposable?.dispose()
        self.restTimer?.invalidate()
    }

    @objc private func conditionsChanged() {
        // The power state may be told from any thread.
        DispatchQueue.main.async { [weak self] in
            self?.refresh()
        }
    }

    @objc private func leftApp() {
        self.remove(animated: false)
    }

    private var isAllowed: Bool {
        return self.chosen != .off && !ProcessInfo.processInfo.isLowPowerModeEnabled && !UIAccessibility.isReduceMotionEnabled
    }

    private func refresh() {
        if self.isAllowed {
            self.wake()
        } else {
            self.remove(animated: false)
        }
    }

    /// Somebody is here: it moves on.
    func wake() {
        guard self.isAllowed, UIApplication.shared.applicationState != .background else {
            return
        }
        self.restTimer?.invalidate()
        self.restTimer = Foundation.Timer.scheduledTimer(withTimeInterval: LuxMotionView.restAfter, repeats: false, block: { [weak self] _ in
            self?.remove(animated: true)
        })
        if self.content == nil || self.shown != self.chosen {
            self.build()
        }
    }

    private func remove(animated: Bool) {
        self.restTimer?.invalidate()
        self.restTimer = nil
        guard let content = self.content else {
            self.isHidden = true
            return
        }
        self.content = nil
        self.shown = .off
        guard animated else {
            content.removeFromSuperlayer()
            self.isHidden = true
            return
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock({ [weak self] in
            content.removeFromSuperlayer()
            if let self, self.content == nil {
                self.isHidden = true
            }
        })
        content.opacity = 0.0
        content.add(luxAnimation("opacity", from: 1.0, to: 0.0, duration: 1.5, repeats: false), forKey: "opacity")
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        if self.content != nil && self.preparedSize != self.bounds.size {
            self.build()
        }
    }

    private func build() {
        let size = self.bounds.size
        guard size.width > 0.0, size.height > 0.0 else {
            return
        }
        self.content?.removeFromSuperlayer()
        self.preparedSize = size
        self.shown = self.chosen
        self.isHidden = false

        let content = CALayer()
        content.frame = CGRect(origin: CGPoint(), size: size)
        switch self.chosen {
        case .off:
            break
        case .aurora:
            self.addLights(to: content, size: size, colors: [0x2dffb3, 0x35c9ff, 0xa66bff], alpha: 0.2, top: -0.05)
        case .ocean:
            self.addLights(to: content, size: size, colors: [0x0f7bff, 0x16d5e8, 0x1b4bd1], alpha: 0.2, top: 0.62)
            self.addParticles(to: content, size: size, kind: .bubbles)
        case .neon:
            self.addFrame(to: content, size: size)
        case .fireflies:
            self.addParticles(to: content, size: size, kind: .fireflies)
        case .stardust:
            self.addParticles(to: content, size: size, kind: .stars)
        case .sakura:
            self.addParticles(to: content, size: size, kind: .petals)
        case .grid:
            self.addGrid(to: content, size: size)
        }
        self.layer.addSublayer(content)
        self.content = content
        content.add(luxAnimation("opacity", from: 0.0, to: 1.0, duration: 0.8, repeats: false), forKey: "opacity")
    }

    // MARK: - Soft lights that wander

    private func addLights(to content: CALayer, size: CGSize, colors: [UInt32], alpha: CGFloat, top: CGFloat) {
        for (index, rgb) in colors.enumerated() {
            let color = UIColor(luxRgb: rgb)
            let light = CAGradientLayer()
            light.type = .radial
            light.colors = [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(alpha * 0.45).cgColor, color.withAlphaComponent(0.0).cgColor]
            light.locations = [0.0, 0.45, 1.0]
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1.0, y: 1.0)
            let width = size.width * 1.5
            let height = size.height * 0.36
            light.bounds = CGRect(x: 0.0, y: 0.0, width: width, height: height)
            let y = size.height * (top + 0.12 + 0.1 * CGFloat(index))
            light.position = CGPoint(x: size.width / 2.0, y: y)
            let shift = size.width * 0.42
            let direction: CGFloat = index % 2 == 0 ? 1.0 : -1.0
            let time = 11.0 + Double(index) * 4.0
            light.add(luxAnimation("position.x", from: size.width / 2.0 - shift * direction, to: size.width / 2.0 + shift * direction, duration: time, repeats: true), forKey: "x")
            light.add(luxAnimation("transform.scale.y", from: 0.75, to: 1.25, duration: time * 0.6, repeats: true), forKey: "scale")
            content.addSublayer(light)
        }
    }

    // MARK: - The neon frame

    private func addFrame(to content: CALayer, size: CGSize) {
        let path = UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size).insetBy(dx: 2.0, dy: 2.0), cornerRadius: min(52.0, size.width * 0.13)).cgPath
        for (rgb, delay) in [(UInt32(0xff2fd0), 0.0), (UInt32(0x23e7ff), 1.6)] {
            let line = CAShapeLayer()
            line.frame = content.bounds
            line.path = path
            line.fillColor = nil
            line.strokeColor = UIColor(luxRgb: rgb).cgColor
            line.lineWidth = 3.0
            line.shadowColor = UIColor(luxRgb: rgb).cgColor
            line.shadowOffset = CGSize()
            line.shadowRadius = 12.0
            line.shadowOpacity = 1.0
            line.opacity = 0.0
            // The glow is drawn once, only its strength changes.
            line.shouldRasterize = true
            line.rasterizationScale = UIScreen.main.scale
            let pulse = luxAnimation("opacity", from: 0.0, to: 0.8, duration: 1.6, repeats: true)
            pulse.beginTime = CACurrentMediaTime() + delay
            line.add(pulse, forKey: "pulse")
            content.addSublayer(line)
        }
    }

    // MARK: - The grid that runs towards the viewer

    private func addGrid(to content: CALayer, size: CGSize) {
        let height = size.height * 0.36
        let step: CGFloat = 44.0
        let holder = CALayer()
        holder.frame = CGRect(x: 0.0, y: size.height - height, width: size.width, height: height)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 260.0
        holder.sublayerTransform = perspective

        let floorSize = CGSize(width: size.width * 3.0, height: height * 3.0)
        let lines = UIBezierPath()
        var x: CGFloat = 0.0
        while x <= floorSize.width {
            lines.move(to: CGPoint(x: x, y: -step))
            lines.addLine(to: CGPoint(x: x, y: floorSize.height))
            x += step
        }
        var y: CGFloat = -step
        while y <= floorSize.height {
            lines.move(to: CGPoint(x: 0.0, y: y))
            lines.addLine(to: CGPoint(x: floorSize.width, y: y))
            y += step
        }
        let surface = CALayer()
        surface.bounds = CGRect(origin: CGPoint(), size: floorSize)
        surface.anchorPoint = CGPoint(x: 0.5, y: 1.0)
        surface.position = CGPoint(x: size.width / 2.0, y: height + 8.0)
        surface.transform = CATransform3DMakeRotation(.pi * 0.36, 1.0, 0.0, 0.0)
        let grid = CAShapeLayer()
        grid.frame = surface.bounds
        grid.path = lines.cgPath
        grid.fillColor = nil
        grid.strokeColor = UIColor(luxRgb: 0xff4fd8).withAlphaComponent(0.4).cgColor
        grid.lineWidth = 1.5
        let run = CABasicAnimation(keyPath: "position.y")
        run.fromValue = grid.position.y
        run.toValue = grid.position.y + step
        run.duration = 1.8
        run.repeatCount = .infinity
        grid.add(run, forKey: "run")
        surface.addSublayer(grid)
        holder.addSublayer(surface)

        // Far away it dissolves.
        let mask = CAGradientLayer()
        mask.frame = holder.bounds
        mask.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
        mask.locations = [0.0, 0.7]
        holder.mask = mask
        content.addSublayer(holder)
    }

    // MARK: - Particles

    private enum Particles {
        case fireflies
        case stars
        case petals
        case bubbles
    }

    private func addParticles(to content: CALayer, size: CGSize, kind: Particles) {
        let emitter = CAEmitterLayer()
        emitter.frame = content.bounds
        let area = min(2.0, size.width * size.height / (400.0 * 850.0))
        let cell = CAEmitterCell()
        cell.contentsScale = LuxMotionView.imageScale
        switch kind {
        case .fireflies:
            emitter.emitterShape = .rectangle
            emitter.emitterMode = .surface
            emitter.emitterPosition = CGPoint(x: size.width / 2.0, y: size.height * 0.55)
            emitter.emitterSize = CGSize(width: size.width, height: size.height * 0.85)
            emitter.renderMode = .additive
            cell.contents = LuxMotionView.glow
            cell.color = UIColor(luxRgb: 0xffe066).withAlphaComponent(0.0).cgColor
            cell.lifetime = 6.0
            cell.birthRate = Float(3.0 * area)
            cell.velocity = 14.0
            cell.velocityRange = 10.0
            cell.emissionRange = .pi * 2.0
            cell.scale = 0.55
            cell.scaleRange = 0.25
            // Brighter up to the middle of its life, the next cell dims it again.
            cell.alphaSpeed = 0.22
            cell.alphaRange = 0.1
        case .stars:
            emitter.emitterShape = .rectangle
            emitter.emitterMode = .surface
            emitter.emitterPosition = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            emitter.emitterSize = size
            emitter.renderMode = .additive
            cell.contents = LuxMotionView.glow
            cell.color = UIColor(luxRgb: 0xcfe2ff).withAlphaComponent(0.8).cgColor
            cell.lifetime = 4.0
            cell.birthRate = Float(14.0 * area)
            cell.velocity = 6.0
            cell.velocityRange = 6.0
            cell.emissionLongitude = -.pi / 2.0
            cell.emissionRange = .pi / 3.0
            cell.scale = 0.16
            cell.scaleRange = 0.12
            cell.alphaSpeed = -0.2
        case .petals:
            emitter.emitterShape = .line
            emitter.emitterPosition = CGPoint(x: size.width * 0.6, y: -16.0)
            emitter.emitterSize = CGSize(width: size.width * 1.3, height: 0.0)
            cell.contents = LuxMotionView.petal
            let speed: CGFloat = 58.0
            let lifetime = (size.height + 60.0) / (speed * 0.75)
            cell.lifetime = Float(lifetime)
            cell.birthRate = Float(22.0 * area / lifetime)
            cell.velocity = speed
            cell.velocityRange = speed * 0.25
            cell.emissionLongitude = .pi * 1.08
            cell.emissionRange = .pi / 9.0
            cell.scale = 0.6
            cell.scaleRange = 0.25
            cell.spin = 0.7
            cell.spinRange = 1.6
            cell.color = UIColor(white: 1.0, alpha: 0.85).cgColor
        case .bubbles:
            emitter.emitterShape = .line
            emitter.emitterPosition = CGPoint(x: size.width / 2.0, y: size.height + 12.0)
            emitter.emitterSize = CGSize(width: size.width, height: 0.0)
            cell.contents = LuxMotionView.bubble
            cell.lifetime = 9.0
            cell.birthRate = Float(1.6 * area)
            cell.velocity = 46.0
            cell.velocityRange = 18.0
            cell.emissionLongitude = 0.0
            cell.emissionRange = .pi / 10.0
            cell.scale = 0.45
            cell.scaleRange = 0.3
            cell.alphaSpeed = -0.1
            cell.color = UIColor(white: 1.0, alpha: 0.7).cgColor
        }
        emitter.emitterCells = [cell]
        // As if it had been there for a while.
        emitter.beginTime = CACurrentMediaTime()
        emitter.timeOffset = 12.0
        content.addSublayer(emitter)
    }

    private static let imageScale: CGFloat = 3.0

    private static let glow: CGImage? = draw(22.0) { context, side in
        let colors = [UIColor(white: 1.0, alpha: 1.0).cgColor, UIColor(white: 1.0, alpha: 0.5).cgColor, UIColor(white: 1.0, alpha: 0.0).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0.0, 0.22, 1.0]) else {
            return
        }
        let center = CGPoint(x: side / 2.0, y: side / 2.0)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0.0, endCenter: center, endRadius: side / 2.0, options: [])
    }

    private static let petal: CGImage? = draw(20.0) { context, side in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: side * 0.5, y: side * 0.96))
        path.addCurve(to: CGPoint(x: side * 0.34, y: side * 0.06), controlPoint1: CGPoint(x: side * 0.02, y: side * 0.7), controlPoint2: CGPoint(x: side * 0.1, y: side * 0.2))
        path.addLine(to: CGPoint(x: side * 0.5, y: side * 0.2))
        path.addLine(to: CGPoint(x: side * 0.66, y: side * 0.06))
        path.addCurve(to: CGPoint(x: side * 0.5, y: side * 0.96), controlPoint1: CGPoint(x: side * 0.9, y: side * 0.2), controlPoint2: CGPoint(x: side * 0.98, y: side * 0.7))
        path.close()
        context.addPath(path.cgPath)
        context.clip()
        let colors = [UIColor(luxRgb: 0xffd9e8).cgColor, UIColor(luxRgb: 0xff8fb8).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0.0, 1.0]) else {
            return
        }
        context.drawLinearGradient(gradient, start: CGPoint(x: side / 2.0, y: 0.0), end: CGPoint(x: side / 2.0, y: side), options: [])
    }

    private static let bubble: CGImage? = draw(24.0) { context, side in
        context.setStrokeColor(UIColor(white: 1.0, alpha: 0.75).cgColor)
        context.setLineWidth(1.2)
        context.strokeEllipse(in: CGRect(x: 1.5, y: 1.5, width: side - 3.0, height: side - 3.0))
        context.setFillColor(UIColor(white: 1.0, alpha: 0.8).cgColor)
        context.fillEllipse(in: CGRect(x: side * 0.28, y: side * 0.24, width: side * 0.16, height: side * 0.16))
    }

    private static func draw(_ side: CGFloat, _ f: (CGContext, CGFloat) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = imageScale
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            f(context.cgContext, side)
        }.cgImage
    }
}

private func luxAnimation(_ key: String, from: CGFloat, to: CGFloat, duration: Double, repeats: Bool) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: key)
    animation.fromValue = from
    animation.toValue = to
    animation.duration = duration
    animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    if repeats {
        animation.autoreverses = true
        animation.repeatCount = .infinity
    }
    return animation
}

private extension UIColor {
    convenience init(luxRgb rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xff) / 255.0, green: CGFloat((rgb >> 8) & 0xff) / 255.0, blue: CGFloat(rgb & 0xff) / 255.0, alpha: 1.0)
    }
}
