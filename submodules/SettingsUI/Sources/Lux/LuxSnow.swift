import Foundation
import UIKit
import UIKit.UIGestureRecognizerSubclass
import SwiftSignalKit
import TelegramCore

/// Puts the snow of the "Snowfall" style over everything the window shows. It is there from the start and falls only
/// when the style and the switch say so.
public func luxInstallSnow(in window: UIWindow) {
    let view = LuxSnowView(frame: window.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    // Over the menus too, whatever is added to the window later.
    view.layer.zPosition = 10000.0
    window.addSubview(view)
    window.addGestureRecognizer(LuxTouchWatcher(touched: { [weak view] in
        view?.wake()
    }))
}

/// Tells about every touch and takes none of them.
private final class LuxTouchWatcher: UIGestureRecognizer {
    private let touched: () -> Void

    init(touched: @escaping () -> Void) {
        self.touched = touched

        super.init(target: nil, action: nil)

        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)

        self.touched()
        self.state = .failed
    }
}

/// The system draws the flakes without waking the app up. To spare the battery no new ones come when nobody has touched
/// the screen for a while: the last ones fall down and the screen rests. In the low power mode there is no snow.
private final class LuxSnowView: UIView {
    private static let restAfter: Double = 45.0

    private var settingsDisposable: Disposable?
    private var restTimer: Foundation.Timer?
    private var isChosen = false
    private var isFalling = false
    private var preparedSize = CGSize()

    override class var layerClass: AnyClass {
        return CAEmitterLayer.self
    }

    private var emitter: CAEmitterLayer {
        return self.layer as! CAEmitterLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.backgroundColor = nil
        self.isHidden = true
        self.emitter.emitterShape = .line
        self.emitter.birthRate = 0.0

        self.settingsDisposable = (LuxSettingsStore.shared.signal
        |> map { settings -> Bool in
            return settings.snow && luxStyleSnows(settings.style)
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            self.isChosen = value
            self.refresh()
        })
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(self.conditionsChanged), name: name, object: nil)
        }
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

    private func refresh() {
        let snows = self.isChosen && !ProcessInfo.processInfo.isLowPowerModeEnabled && !UIAccessibility.isReduceMotionEnabled
        if snows {
            if self.isHidden {
                self.isHidden = false
                self.prepare(force: true)
            }
            self.wake()
        } else {
            self.restTimer?.invalidate()
            self.restTimer = nil
            self.isFalling = false
            self.emitter.birthRate = 0.0
            self.isHidden = true
        }
    }

    /// Somebody is here: the snow goes on.
    func wake() {
        guard !self.isHidden else {
            return
        }
        self.restTimer?.invalidate()
        self.restTimer = Foundation.Timer.scheduledTimer(withTimeInterval: LuxSnowView.restAfter, repeats: false, block: { [weak self] _ in
            guard let self else {
                return
            }
            self.isFalling = false
            self.emitter.birthRate = 0.0
        })
        if !self.isFalling {
            self.isFalling = true
            self.emitter.birthRate = 1.0
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.prepare(force: false)
    }

    private func prepare(force: Bool) {
        let size = self.bounds.size
        guard !self.isHidden, size.width > 0.0, size.height > 0.0, force || self.preparedSize != size else {
            return
        }
        self.preparedSize = size
        self.emitter.emitterPosition = CGPoint(x: size.width / 2.0, y: -12.0)
        self.emitter.emitterSize = CGSize(width: size.width * 1.1, height: 0.0)
        // As if it had been falling for a while, so that the screen is full of snow at once.
        self.emitter.beginTime = CACurrentMediaTime()
        self.emitter.timeOffset = 20.0
        self.emitter.emitterCells = LuxSnowView.cells(size: size)
    }

    /// Small flakes are far away: they are slower and there are more of them.
    private static func cells(size: CGSize) -> [CAEmitterCell] {
        let area = min(2.0, size.width * size.height / (400.0 * 850.0))
        let kinds: [(name: String, image: CGImage?, count: CGFloat, radius: CGFloat, speed: CGFloat, alpha: CGFloat, spin: CGFloat)] = [
            ("far", softFlake, 34.0, 2.2, 48.0, 0.65, 0.0),
            ("middle", softFlake, 18.0, 3.4, 66.0, 0.8, 0.0),
            ("near", crystalFlake, 12.0, 6.0, 96.0, 0.95, 0.6)
        ]
        return kinds.map { kind in
            let cell = CAEmitterCell()
            cell.name = kind.name
            cell.contents = kind.image
            cell.contentsScale = flakeScale
            let lifetime = (size.height + 40.0) / (kind.speed * 0.8)
            cell.lifetime = Float(lifetime)
            cell.birthRate = Float(kind.count * area / lifetime)
            cell.velocity = kind.speed
            cell.velocityRange = kind.speed * 0.2
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 10.0
            cell.scale = kind.radius * 2.0 / flakeSide
            cell.scaleRange = cell.scale * 0.3
            cell.color = UIColor(white: 1.0, alpha: kind.alpha).cgColor
            cell.spin = kind.spin
            cell.spinRange = kind.spin * 2.0
            return cell
        }
    }

    private static let flakeSide: CGFloat = 14.0
    private static let flakeScale: CGFloat = 3.0

    private static let softFlake: CGImage? = drawFlake { context, side in
        let colors = [UIColor(white: 1.0, alpha: 1.0).cgColor, UIColor(white: 1.0, alpha: 0.95).cgColor, UIColor(white: 1.0, alpha: 0.0).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0.0, 0.42, 1.0]) else {
            return
        }
        let center = CGPoint(x: side / 2.0, y: side / 2.0)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0.0, endCenter: center, endRadius: side / 2.0, options: [])
    }

    private static let crystalFlake: CGImage? = drawFlake { context, side in
        context.setStrokeColor(UIColor.white.cgColor)
        context.setLineCap(.round)
        context.setLineWidth(side * 0.075)
        context.translateBy(x: side / 2.0, y: side / 2.0)
        for _ in 0 ..< 6 {
            context.move(to: CGPoint())
            context.addLine(to: CGPoint(x: 0.0, y: -side * 0.44))
            context.move(to: CGPoint(x: 0.0, y: -side * 0.25))
            context.addLine(to: CGPoint(x: -side * 0.12, y: -side * 0.37))
            context.move(to: CGPoint(x: 0.0, y: -side * 0.25))
            context.addLine(to: CGPoint(x: side * 0.12, y: -side * 0.37))
            context.strokePath()
            context.rotate(by: .pi / 3.0)
        }
    }

    private static func drawFlake(_ draw: (CGContext, CGFloat) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = flakeScale
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: flakeSide, height: flakeSide), format: format).image { context in
            draw(context.cgContext, flakeSide)
        }.cgImage
    }
}
