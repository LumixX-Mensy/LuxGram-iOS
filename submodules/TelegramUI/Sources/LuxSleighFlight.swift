import Foundation
import UIKit
import AVFoundation
import AudioToolbox
import AppBundle
import TelegramCore
import LuxSleigh

/// Another account comes with Santa: he flies by in his sleigh and pulls an arc of liquid glass over the screen. Before
/// it is a picture of the old account, behind it the new one, which works already: all touches go through to it.
final class LuxSleighFlight: UIView {
    /// A frame that comes late moves the sleigh on by no more than this: it goes slower for a moment, but doesn't jump.
    private static let longestFrame: Double = 0.024
    /// The tab that was touched comes to rest first, a picture of it half-way would stand still for too long.
    private static let restTime: Double = 0.18
    /// Pixels for a unit. The glass is soft, and nobody sees every pixel of what flies by.
    private static let glassDetail: CGFloat = 1.6

    private static weak var shown: LuxSleighFlight?

    private let scene: LuxSantaScene
    private let unit: CGFloat
    private let madeFor: CGSize
    private let before: CGImage
    private let holder = UIView()
    private let old: UIView
    private let rest = CAShapeLayer()
    private let glass = CALayer()
    private let behind: LuxSantaLayer
    private let team: LuxSantaLayer
    private let front: LuxSantaLayer
    private let bells: LuxBells?
    private let bell = UIImpactFeedbackGenerator(style: .soft)
    private let echo = UIImpactFeedbackGenerator(style: .light)

    private var link: CADisplayLink?
    private var last: Double = 0.0
    private var at: Double = 0.0
    private var shaken = 0

    /// `change` puts the new account on the screen and gives its view, or nil if it is not needed any more. It is called
    /// once, right away or when the picture of the old account is taken.
    static func fly(over container: UIView, change: @escaping () -> UIView?) {
        self.shown?.finish()
        guard LuxSettings.current.sleigh, !UIAccessibility.isReduceMotionEnabled, let scene = container.window?.windowScene, scene.activationState == .foregroundActive else {
            let _ = change()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + self.restTime) {
            guard container.window != nil, let flight = LuxSleighFlight(over: container) else {
                let _ = change()
                return
            }
            self.shown?.finish()
            self.shown = flight
            container.addSubview(flight)
            guard let new = change() else {
                flight.finish()
                return
            }
            container.bringSubviewToFront(flight)
            // The new account needs a moment, nothing must jump because of it.
            DispatchQueue.main.async {
                DispatchQueue.main.async {
                    flight.start(new: new)
                }
            }
        }
    }

    private init?(over container: UIView) {
        let size = container.bounds.size
        guard size.width > 0.0, size.height > 0.0 else {
            return nil
        }
        // On a tablet Santa is larger, but not as much as the screen is.
        let side = min(size.width, size.height)
        let unit = side / 360.0 / max(1.0, side / 520.0)
        guard let before = LuxSleighFlight.picture(of: container, detail: LuxSleighFlight.glassDetail / unit, afterUpdates: false), let edge = container.snapshotView(afterScreenUpdates: false), let old = container.snapshotView(afterScreenUpdates: false) else {
            return nil
        }
        let scene = LuxSantaScene(size: size, unit: unit)
        self.scene = scene
        self.unit = unit
        self.madeFor = size
        self.before = before
        self.old = old
        self.behind = LuxSantaLayer(draw: { scene.drawBehind($0, time: $1) })
        self.team = LuxSantaLayer(draw: { scene.drawTeam($0, time: $1) })
        self.front = LuxSantaLayer(draw: { scene.drawFront($0, time: $1) })
        self.bells = LuxSettings.current.sleighBells ? LuxBells() : nil

        super.init(frame: container.bounds)

        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.clipsToBounds = true
        self.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        self.holder.frame = self.bounds
        self.addSubview(self.holder)
        // The glass pushes the old account a little to the right. What is left of it then stays as it was.
        edge.frame = self.bounds
        self.holder.addSubview(edge)
        old.frame = self.bounds
        self.holder.addSubview(old)

        self.glass.frame = self.bounds
        self.glass.contentsGravity = .resize
        self.layer.addSublayer(self.glass)

        // Snow has no edges, few pixels are enough. The sleigh is drawn as sharp as the screen is.
        for part in [self.behind, self.team, self.front] {
            part.contentsScale = part === self.team ? min(container.window?.screen.scale ?? 2.0, 3.0) : 1.5
            if part !== self.team {
                part.frame = self.bounds
            }
            self.layer.addSublayer(part)
        }
        self.bell.prepare()
        self.echo.prepare()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.link?.invalidate()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // A picture can't be turned or stretched, a new size ends it all.
        if self.bounds.size != self.madeFor {
            self.finish()
        }
    }

    private static func picture(of view: UIView, detail: CGFloat, afterUpdates: Bool) -> CGImage? {
        let bounds = CGRect(origin: CGPoint(), size: view.bounds.size)
        guard bounds.width > 0.0, bounds.height > 0.0 else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = detail
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(bounds: bounds, format: format).image(actions: { _ in
            let _ = view.drawHierarchy(in: bounds, afterScreenUpdates: afterUpdates)
        }).cgImage
    }

    private func start(new: UIView) {
        guard self.window != nil, self.link == nil, let after = LuxSleighFlight.picture(of: new, detail: LuxSleighFlight.glassDetail / self.unit, afterUpdates: true) else {
            self.finish()
            return
        }
        self.scene.setPictures(before: self.before, after: after, detail: LuxSleighFlight.glassDetail)
        self.rest.path = self.scene.rest(at: 0.0)
        self.holder.layer.mask = self.rest

        let link = CADisplayLink(target: LuxSleighTarget(self), selector: #selector(LuxSleighTarget.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30.0, maximum: 60.0, preferred: 60.0)
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    fileprivate func tick(_ link: CADisplayLink) {
        if self.last == 0.0 {
            self.bells?.ring()
        } else {
            self.at += min(max(link.timestamp - self.last, 0.0), LuxSleighFlight.longestFrame)
        }
        self.last = link.timestamp
        if self.at >= self.scene.all || self.window == nil {
            self.finish()
            return
        }
        self.shake()
        self.update()
    }

    /// The phone trembles a little with every shake of the bells, as if the sleigh went by in the hand.
    private func shake() {
        guard self.shaken < LuxSantaScene.shakeCount(), self.at >= LuxSantaScene.shakeTime(self.shaken) else {
            return
        }
        let strength = CGFloat(LuxSantaScene.shakeStrength(self.shaken))
        self.shaken += 1
        self.bell.impactOccurred(intensity: 0.70 * strength)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
            guard let self else {
                return
            }
            self.echo.impactOccurred(intensity: 0.45 * strength)
            self.bell.prepare()
            self.echo.prepare()
        }
    }

    private func update() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let pulls = self.at < self.scene.gone
        self.holder.isHidden = !pulls
        if pulls {
            self.rest.path = self.scene.rest(at: self.at)
            self.old.frame = CGRect(origin: CGPoint(x: self.scene.push(at: self.at), y: 0.0), size: self.madeFor)
        }
        self.glass.contents = self.scene.glass(at: self.at)
        let place = self.scene.teamFrame(at: self.at)
        self.team.isHidden = place.isNull
        if !place.isNull {
            self.team.frame = place
            self.team.show(self.at)
        }
        self.behind.show(self.at)
        self.front.show(self.at)
        CATransaction.commit()
    }

    private func finish() {
        self.link?.invalidate()
        self.link = nil
        self.removeFromSuperview()
    }
}

/// A part of the picture, drawn anew for every moment.
private final class LuxSantaLayer: CALayer {
    private let paint: ((CGContext, Double) -> Void)?
    private var time: Double = 0.0

    init(draw: @escaping (CGContext, Double) -> Void) {
        self.paint = draw

        super.init()

        self.isOpaque = false
    }

    override init(layer: Any) {
        self.paint = nil

        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ time: Double) {
        self.time = time
        self.setNeedsDisplay()
    }

    override func draw(in context: CGContext) {
        // The parts are drawn in the places of the whole screen.
        context.translateBy(x: -self.frame.minX, y: -self.frame.minY)
        self.paint?(context, self.time)
    }
}

/// The bells of the sleigh, quietly. A sound of the system is silent when the phone is, and doesn't stop any music.
private final class LuxBells {
    private let sound: SystemSoundID

    init?() {
        var sound: SystemSoundID = 0
        guard AVAudioSession.sharedInstance().category != .playAndRecord, let path = getAppBundle().path(forResource: "lux_bells", ofType: "wav"), AudioServicesCreateSystemSoundID(URL(fileURLWithPath: path) as CFURL, &sound) == noErr else {
            return nil
        }
        self.sound = sound
    }

    deinit {
        AudioServicesDisposeSystemSoundID(self.sound)
    }

    func ring() {
        // It lives until the last bell is over.
        AudioServicesPlaySystemSoundWithCompletion(self.sound, {
            withExtendedLifetime(self) {
            }
        })
    }
}

/// The link of the screen keeps what it calls, so it calls this one.
private final class LuxSleighTarget: NSObject {
    private weak var flight: LuxSleighFlight?

    init(_ flight: LuxSleighFlight) {
        self.flight = flight

        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        if let flight = self.flight {
            flight.tick(link)
        } else {
            link.invalidate()
        }
    }
}
