import Foundation
import UIKit
import Display
import TelegramPresentationData

/// The size of a recording while it grows. The writer puts it on the disk in pieces, between them it goes on at the same rate.
struct LuxRecordedSize {
    private var path: String = ""
    private var bytes: Int64 = 0
    private var seconds: Double = 0.0

    mutating func update(path: String, seconds: Double, bitrate: Int) -> Int64 {
        if self.path != path {
            self = LuxRecordedSize()
            self.path = path
        }
        if let size = LuxRecordedSize.fileSize(path), size != self.bytes {
            self.bytes = size
            self.seconds = seconds
        }
        let rate = self.seconds > 2.0 ? Double(self.bytes) / self.seconds : Double(bitrate) / 8.0
        return self.bytes + Int64(max(0.0, seconds - self.seconds) * rate)
    }

    static func fileSize(_ path: String) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path), let size = attributes[.size] as? NSNumber else {
            return nil
        }
        return size.int64Value
    }
}

/// What the camera records now: time, resolution, frames, bitrate, whether it is steadied and how much it takes.
func luxRecordingDescription(strings: PresentationStrings, seconds: Double, side: Int, fps: Int, bitrate: Int, isStabilized: Bool, bytes: Int64) -> String {
    let separator = luxString(strings, en: ".", ru: ",")
    let number: (Double) -> String = { value in
        return String(format: "%.1f", value).replacingOccurrences(of: ".", with: separator)
    }
    let whole = Int(seconds)
    var parts: [String] = []
    parts.append(String(format: "%d:%02d", whole / 60, whole % 60))
    parts.append(side >= 2160 ? "4K" : "\(side)p")
    parts.append("\(fps)" + luxString(strings, en: " FPS", ru: " к/с"))
    parts.append(number(Double(bitrate) / 1_000_000.0) + luxString(strings, en: " Mbps", ru: " Мбит/с"))
    if isStabilized {
        parts.append(luxString(strings, en: "steady", ru: "стаб."))
    }
    parts.append("≈ " + number(Double(bytes) / 1_048_576.0) + luxString(strings, en: " MB", ru: " МБ"))
    return parts.joined(separator: " · ")
}

/// The line over the picture.
final class LuxRecordInfoView: UIView {
    private let label: UILabel

    init() {
        self.label = UILabel()

        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.backgroundColor = UIColor(white: 0.0, alpha: 0.45)
        self.clipsToBounds = true
        self.label.font = UIFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .medium)
        self.label.textColor = .white
        self.label.textAlignment = .center
        self.label.adjustsFontSizeToFitWidth = true
        self.label.minimumScaleFactor = 0.6
        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var text: String {
        get {
            return self.label.text ?? ""
        } set(value) {
            if self.label.text != value {
                self.label.text = value
            }
        }
    }

    /// The width does not jump with every digit.
    func update(center: CGPoint, maxWidth: CGFloat) {
        let textWidth = self.label.sizeThatFits(CGSize(width: 1000.0, height: 28.0)).width
        let width = min(maxWidth, ceil((textWidth + 28.0) / 8.0) * 8.0)
        self.frame = CGRect(x: floor(center.x - width / 2.0), y: floor(center.y - 14.0), width: width, height: 28.0)
        self.layer.cornerRadius = 14.0
        self.label.frame = self.bounds.insetBy(dx: 12.0, dy: 0.0)
    }
}

/// Darker to the left, brighter to the right, in the middle the camera decides itself. Two taps bring it back there.
final class LuxExposureSlider: UIView {
    private let slider: UISlider
    private let changed: (CGFloat) -> Void

    init(changed: @escaping (CGFloat) -> Void) {
        self.slider = UISlider()
        self.changed = changed

        super.init(frame: CGRect())

        self.backgroundColor = UIColor(white: 0.0, alpha: 0.35)
        self.clipsToBounds = true

        self.slider.minimumValue = -1.0
        self.slider.maximumValue = 1.0
        self.slider.value = 0.0
        self.slider.minimumTrackTintColor = UIColor(white: 1.0, alpha: 0.9)
        self.slider.maximumTrackTintColor = UIColor(white: 1.0, alpha: 0.3)
        let configuration = UIImage.SymbolConfiguration(pointSize: 15.0, weight: .medium)
        self.slider.minimumValueImage = UIImage(systemName: "sun.min.fill", withConfiguration: configuration)
        self.slider.maximumValueImage = UIImage(systemName: "sun.max.fill", withConfiguration: configuration)
        self.slider.tintColor = .white
        self.slider.addTarget(self, action: #selector(self.sliderChanged), for: .valueChanged)
        self.addSubview(self.slider)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(self.reset))
        doubleTap.numberOfTapsRequired = 2
        self.addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var value: CGFloat {
        return CGFloat(self.slider.value)
    }

    func setAccessibility(label: String) {
        self.slider.accessibilityLabel = label
    }

    @objc private func sliderChanged() {
        // The middle holds the slider a little, so that it is easy to find again.
        if abs(self.slider.value) < 0.06 {
            self.slider.value = 0.0
        }
        self.changed(self.value)
    }

    @objc private func reset() {
        self.slider.setValue(0.0, animated: true)
        self.changed(0.0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.layer.cornerRadius = self.bounds.height / 2.0
        self.slider.frame = self.bounds.insetBy(dx: 14.0, dy: 0.0)
    }
}

/// Closer to the right, to the left the picture as the camera sees it. Two taps bring it back there.
final class LuxZoomSlider: UIView {
    private static let maximumZoom: CGFloat = 10.0

    private let slider: UISlider
    private let changed: (CGFloat) -> Void

    init(changed: @escaping (CGFloat) -> Void) {
        self.slider = UISlider()
        self.changed = changed

        super.init(frame: CGRect())

        self.backgroundColor = UIColor(white: 0.0, alpha: 0.35)
        self.clipsToBounds = true

        self.slider.minimumValue = 0.0
        self.slider.maximumValue = 1.0
        self.slider.value = 0.0
        self.slider.minimumTrackTintColor = UIColor(white: 1.0, alpha: 0.9)
        self.slider.maximumTrackTintColor = UIColor(white: 1.0, alpha: 0.3)
        let configuration = UIImage.SymbolConfiguration(pointSize: 15.0, weight: .medium)
        self.slider.minimumValueImage = UIImage(systemName: "minus.magnifyingglass", withConfiguration: configuration)
        self.slider.maximumValueImage = UIImage(systemName: "plus.magnifyingglass", withConfiguration: configuration)
        self.slider.tintColor = .white
        self.slider.addTarget(self, action: #selector(self.sliderChanged), for: .valueChanged)
        self.addSubview(self.slider)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(self.reset))
        doubleTap.numberOfTapsRequired = 2
        self.addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Every step to the right makes the picture larger by the same part.
    var zoom: CGFloat {
        return pow(LuxZoomSlider.maximumZoom, CGFloat(self.slider.value))
    }

    func setAccessibility(label: String) {
        self.slider.accessibilityLabel = label
    }

    @objc private func sliderChanged() {
        self.changed(self.zoom)
    }

    @objc private func reset() {
        self.slider.setValue(0.0, animated: true)
        self.changed(1.0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.layer.cornerRadius = self.bounds.height / 2.0
        self.slider.frame = self.bounds.insetBy(dx: 14.0, dy: 0.0)
    }
}

/// How round the corners of a square video message are while it is recorded.
let luxSquareCornerRadius: CGFloat = 28.0
