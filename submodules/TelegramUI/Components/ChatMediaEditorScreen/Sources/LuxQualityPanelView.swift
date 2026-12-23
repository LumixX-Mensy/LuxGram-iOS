import Foundation
import UIKit
import Display
import TelegramCore
import MediaEditor

/// A size a video can be sent in. The last one is the video as it is in the library.
struct LuxQualityStop: Equatable {
    let preset: MediaQualityPreset
    let title: String
    let dimensions: PixelDimensions
    /// The size as text, empty when it is not known.
    let weight: String
}

/// What stands between "Cancel" and "Done" while the size of a video is chosen.
public enum LuxQualityKind: String, CaseIterable {
    case sd = "SD"
    case hd = "HD"
    case os = "OS"

    init(preset: MediaQualityPreset) {
        switch preset {
        case .passthrough:
            self = .os
        case .compressedHigh, .compressedVeryHigh:
            self = .hd
        default:
            self = .sd
        }
    }
}

/// From the smallest file to the original one.
private let luxQualityColors: [UInt32] = [0x37d3f7, 0x2f86ff, 0x8b5cff, 0xff4f9e, 0xffb938]

private func luxQualityColor(_ share: CGFloat) -> UIColor {
    let position = max(0.0, min(1.0, share)) * CGFloat(luxQualityColors.count - 1)
    let index = min(Int(position), luxQualityColors.count - 2)
    let part = position - CGFloat(index)
    let from = luxQualityColors[index]
    let to = luxQualityColors[index + 1]
    func mix(_ shift: UInt32) -> CGFloat {
        let a = CGFloat((from >> shift) & 0xff)
        let b = CGFloat((to >> shift) & 0xff)
        return (a + (b - a) * part) / 255.0
    }
    return UIColor(red: mix(16), green: mix(8), blue: mix(0), alpha: 1.0)
}

/// A thick coloured line with a stop for every size instead of the small dots.
final class LuxQualityPanelView: UIView {
    private static let side: CGFloat = 10.0
    private static let inset: CGFloat = 18.0
    private static let lineTop: CGFloat = 66.0
    private static let lineHeight: CGFloat = 26.0
    private static let knobSize: CGFloat = 34.0

    private let cardView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let titleLabel = UILabel()
    private let detailsLabel = UILabel()
    private let weightLabel = UILabel()
    private let trackView = UIView()
    private let fillView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let knobView = UIView()
    private let knobDotView = UIView()
    private var dotViews: [UIView] = []
    private var stopLabels: [UILabel] = []
    private var stopWeightLabels: [UILabel] = []
    private let hapticFeedback = HapticFeedback()

    private var stops: [LuxQualityStop] = []
    private var selectedIndex = 0
    private var contentWidth: CGFloat = 0.0
    private var isTracking = false

    var selectionUpdated: ((MediaQualityPreset) -> Void)?
    var trackingUpdated: ((Bool) -> Void)?

    /// Of the file in the library, zero while it is not known.
    var originalSize: Int64 = 0

    init(title: String) {
        super.init(frame: .zero)

        self.cardView.clipsToBounds = true
        self.cardView.layer.cornerRadius = 26.0
        self.cardView.isUserInteractionEnabled = false
        self.addSubview(self.cardView)

        self.titleLabel.font = Font.with(size: 22.0, design: .round, weight: .bold)
        self.titleLabel.textColor = .white
        self.detailsLabel.font = Font.regular(12.0)
        self.detailsLabel.textColor = UIColor(white: 1.0, alpha: 0.55)
        self.weightLabel.font = Font.with(size: 18.0, design: .round, weight: .bold)
        self.weightLabel.textAlignment = .right
        self.addSubview(self.titleLabel)
        self.addSubview(self.detailsLabel)
        self.addSubview(self.weightLabel)

        self.trackView.backgroundColor = UIColor(white: 1.0, alpha: 0.15)
        self.trackView.layer.cornerRadius = LuxQualityPanelView.lineHeight / 2.0
        self.trackView.isUserInteractionEnabled = false
        self.addSubview(self.trackView)

        self.gradientLayer.colors = luxQualityColors.map { UIColor(rgb: $0).cgColor }
        self.gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        self.gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        self.fillView.clipsToBounds = true
        self.fillView.layer.cornerRadius = LuxQualityPanelView.lineHeight / 2.0
        self.fillView.isUserInteractionEnabled = false
        self.fillView.layer.addSublayer(self.gradientLayer)
        self.addSubview(self.fillView)

        self.knobView.backgroundColor = .white
        self.knobView.bounds = CGRect(x: 0.0, y: 0.0, width: LuxQualityPanelView.knobSize, height: LuxQualityPanelView.knobSize)
        self.knobView.layer.cornerRadius = LuxQualityPanelView.knobSize / 2.0
        self.knobView.layer.shadowColor = UIColor.black.cgColor
        self.knobView.layer.shadowOpacity = 0.3
        self.knobView.layer.shadowRadius = 5.0
        self.knobView.layer.shadowOffset = CGSize(width: 0.0, height: 2.0)
        self.knobView.isUserInteractionEnabled = false
        self.knobDotView.frame = self.knobView.bounds.insetBy(dx: 11.0, dy: 11.0)
        self.knobDotView.layer.cornerRadius = 6.0
        self.knobView.addSubview(self.knobDotView)
        self.addSubview(self.knobView)

        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.pressed(_:)))
        recognizer.minimumPressDuration = 0.0
        self.addGestureRecognizer(recognizer)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .adjustable
        self.accessibilityLabel = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func share(_ index: Int) -> CGFloat {
        return self.stops.count > 1 ? CGFloat(index) / CGFloat(self.stops.count - 1) : 1.0
    }

    private func position(_ share: CGFloat) -> CGFloat {
        let from = LuxQualityPanelView.side + LuxQualityPanelView.inset + LuxQualityPanelView.knobSize / 2.0
        return from + max(0.0, self.contentWidth - from * 2.0) * share
    }

    private func share(at x: CGFloat) -> CGFloat {
        let from = self.position(0.0)
        let till = self.position(1.0)
        return till > from ? max(0.0, min(1.0, (x - from) / (till - from))) : 1.0
    }

    private func place(_ share: CGFloat) {
        let left = LuxQualityPanelView.side + LuxQualityPanelView.inset
        let middle = self.position(share)
        self.knobView.center = CGPoint(x: middle, y: LuxQualityPanelView.lineTop + LuxQualityPanelView.lineHeight / 2.0)
        self.knobDotView.backgroundColor = luxQualityColor(share)
        self.fillView.frame = CGRect(x: left, y: LuxQualityPanelView.lineTop, width: middle - left + LuxQualityPanelView.lineHeight / 2.0, height: LuxQualityPanelView.lineHeight)
    }

    private func glide() {
        UIView.animate(withDuration: 0.4, delay: 0.0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.place(self.share(self.selectedIndex))
            self.knobView.transform = .identity
        })
    }

    func update(stops: [LuxQualityStop], selected: MediaQualityPreset, size: CGSize) {
        let index = stops.firstIndex(where: { $0.preset == selected }) ?? 0
        let isFirst = self.stops.isEmpty
        let widthChanged = self.contentWidth != size.width
        let indexChanged = self.selectedIndex != index
        self.stops = stops
        self.selectedIndex = index
        self.contentWidth = size.width
        guard index < stops.count else {
            return
        }

        while self.stopLabels.count < stops.count {
            let dotView = UIView()
            dotView.bounds = CGRect(x: 0.0, y: 0.0, width: 6.0, height: 6.0)
            dotView.layer.cornerRadius = 3.0
            dotView.backgroundColor = UIColor(white: 1.0, alpha: 0.6)
            dotView.isUserInteractionEnabled = false
            self.insertSubview(dotView, belowSubview: self.knobView)
            self.dotViews.append(dotView)

            let label = UILabel()
            label.font = Font.semibold(12.0)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
            self.addSubview(label)
            self.stopLabels.append(label)

            let weightLabel = UILabel()
            weightLabel.font = Font.regular(10.0)
            weightLabel.textAlignment = .center
            weightLabel.adjustsFontSizeToFitWidth = true
            weightLabel.minimumScaleFactor = 0.7
            self.addSubview(weightLabel)
            self.stopWeightLabels.append(weightLabel)
        }

        let left = LuxQualityPanelView.side + LuxQualityPanelView.inset
        let width = max(0.0, size.width - left * 2.0)
        self.cardView.frame = CGRect(origin: .zero, size: size).insetBy(dx: LuxQualityPanelView.side, dy: 0.0)
        self.titleLabel.frame = CGRect(x: left, y: 10.0, width: width * 0.6, height: 28.0)
        self.detailsLabel.frame = CGRect(x: left, y: 38.0, width: width, height: 16.0)
        self.weightLabel.frame = CGRect(x: left + width * 0.6, y: 10.0, width: width * 0.4, height: 28.0)
        self.trackView.frame = CGRect(x: left, y: LuxQualityPanelView.lineTop, width: width, height: LuxQualityPanelView.lineHeight)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gradientLayer.frame = CGRect(x: 0.0, y: 0.0, width: width, height: LuxQualityPanelView.lineHeight)
        CATransaction.commit()

        let stop = stops[index]
        self.titleLabel.text = stop.title
        self.detailsLabel.text = "MP4 • \(stop.dimensions.width)×\(stop.dimensions.height)"
        self.weightLabel.text = stop.weight
        self.weightLabel.textColor = luxQualityColor(self.share(index))
        self.accessibilityValue = "\(stop.title), \(stop.weight)"

        let room = floor(width / CGFloat(max(1, stops.count)))
        for i in 0 ..< self.stopLabels.count {
            let isShown = i < stops.count
            self.dotViews[i].isHidden = !isShown
            self.stopLabels[i].isHidden = !isShown
            self.stopWeightLabels[i].isHidden = !isShown
            if !isShown {
                continue
            }
            let middle = self.position(self.share(i))
            let x = max(left - 6.0, min(left + width + 6.0 - room, middle - room / 2.0))
            self.dotViews[i].center = CGPoint(x: middle, y: LuxQualityPanelView.lineTop + LuxQualityPanelView.lineHeight / 2.0)
            self.stopLabels[i].text = stops[i].title
            self.stopLabels[i].textColor = UIColor(white: 1.0, alpha: i == index ? 1.0 : 0.6)
            self.stopLabels[i].frame = CGRect(x: x, y: 101.0, width: room, height: 15.0)
            self.stopWeightLabels[i].text = stops[i].weight
            self.stopWeightLabels[i].textColor = UIColor(white: 1.0, alpha: i == index ? 0.9 : 0.42)
            self.stopWeightLabels[i].frame = CGRect(x: x, y: 116.0, width: room, height: 13.0)
        }

        if self.isTracking {
            return
        }
        if isFirst || widthChanged {
            self.place(self.share(index))
        } else if indexChanged {
            self.glide()
        }
    }

    private func select(_ index: Int) {
        guard index != self.selectedIndex, index >= 0, index < self.stops.count else {
            return
        }
        self.hapticFeedback.tap()
        self.selectionUpdated?(self.stops[index].preset)
    }

    @objc private func pressed(_ recognizer: UILongPressGestureRecognizer) {
        let point = recognizer.location(in: self)
        switch recognizer.state {
        case .began:
            guard self.stops.count > 1, point.y > LuxQualityPanelView.lineTop - 14.0 else {
                return
            }
            self.isTracking = true
            self.trackingUpdated?(true)
            let share = self.share(at: point.x)
            UIView.animate(withDuration: 0.16, delay: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                self.place(share)
                self.knobView.transform = CGAffineTransform(scaleX: 1.15, y: 1.15)
            })
            self.select(Int((share * CGFloat(self.stops.count - 1)).rounded()))
        case .changed:
            guard self.isTracking else {
                return
            }
            let share = self.share(at: point.x)
            self.place(share)
            self.select(Int((share * CGFloat(self.stops.count - 1)).rounded()))
        case .ended, .cancelled, .failed:
            guard self.isTracking else {
                return
            }
            self.isTracking = false
            self.trackingUpdated?(false)
            self.glide()
        default:
            break
        }
    }

    override func accessibilityIncrement() {
        self.select(self.selectedIndex + 1)
    }

    override func accessibilityDecrement() {
        self.select(self.selectedIndex - 1)
    }
}
