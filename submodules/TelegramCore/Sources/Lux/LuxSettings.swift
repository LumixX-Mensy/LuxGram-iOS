import Foundation
import SwiftSignalKit

/// Everything LuxGram adds to Telegram and the user can switch. The values never leave the device: they are kept in
/// the app group's defaults, so the share and notification extensions follow the same rules as the app.
public struct LuxSettings: Codable, Equatable {
    // Ghost mode, each part on its own.
    public var hideRead: Bool = false
    public var hideOnline: Bool = false
    public var hideTyping: Bool = false
    public var hideStories: Bool = false

    // Messages.
    public var keepDeleted: Bool = true
    public var keepEdits: Bool = true
    public var deletedMark: String = "🗑"
    public var allowCopying: Bool = true
    public var cleanFiles: Bool = true
    public var askBeforeCall: Bool = false
    public var hiddenMenuItems: [String] = []

    // Appearance.
    public var style: Int32 = 0
    public var snow: Bool = true
    public var hidePhone: Bool = false
    public var folderTags: Bool = false

    // Video messages.
    public var roundSquare: Bool = false
    public var roundInfo: Bool = true
    public var roundExposure: Bool = true
    public var roundSide: Int32 = 480
    public var roundBitrate: Int32 = 0

    // Voice and video messages: who speaks in them, zero is the user's own voice.
    public var voice: Int32 = 0

    public init() {
    }

    /// A value the stored settings do not have yet keeps its default, so an update never resets the others.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let base = LuxSettings()
        self.hideRead = try values.decodeIfPresent(Bool.self, forKey: .hideRead) ?? base.hideRead
        self.hideOnline = try values.decodeIfPresent(Bool.self, forKey: .hideOnline) ?? base.hideOnline
        self.hideTyping = try values.decodeIfPresent(Bool.self, forKey: .hideTyping) ?? base.hideTyping
        self.hideStories = try values.decodeIfPresent(Bool.self, forKey: .hideStories) ?? base.hideStories
        self.keepDeleted = try values.decodeIfPresent(Bool.self, forKey: .keepDeleted) ?? base.keepDeleted
        self.keepEdits = try values.decodeIfPresent(Bool.self, forKey: .keepEdits) ?? base.keepEdits
        self.deletedMark = try values.decodeIfPresent(String.self, forKey: .deletedMark) ?? base.deletedMark
        self.allowCopying = try values.decodeIfPresent(Bool.self, forKey: .allowCopying) ?? base.allowCopying
        self.cleanFiles = try values.decodeIfPresent(Bool.self, forKey: .cleanFiles) ?? base.cleanFiles
        self.askBeforeCall = try values.decodeIfPresent(Bool.self, forKey: .askBeforeCall) ?? base.askBeforeCall
        self.hiddenMenuItems = try values.decodeIfPresent([String].self, forKey: .hiddenMenuItems) ?? base.hiddenMenuItems
        self.style = try values.decodeIfPresent(Int32.self, forKey: .style) ?? base.style
        self.snow = try values.decodeIfPresent(Bool.self, forKey: .snow) ?? base.snow
        self.hidePhone = try values.decodeIfPresent(Bool.self, forKey: .hidePhone) ?? base.hidePhone
        self.folderTags = try values.decodeIfPresent(Bool.self, forKey: .folderTags) ?? base.folderTags
        self.roundSquare = try values.decodeIfPresent(Bool.self, forKey: .roundSquare) ?? base.roundSquare
        self.roundInfo = try values.decodeIfPresent(Bool.self, forKey: .roundInfo) ?? base.roundInfo
        self.roundExposure = try values.decodeIfPresent(Bool.self, forKey: .roundExposure) ?? base.roundExposure
        self.roundSide = try values.decodeIfPresent(Int32.self, forKey: .roundSide) ?? base.roundSide
        self.roundBitrate = try values.decodeIfPresent(Int32.self, forKey: .roundBitrate) ?? base.roundBitrate
        let voice = try values.decodeIfPresent(Int32.self, forKey: .voice) ?? base.voice
        self.voice = (0 ... 5).contains(voice) ? voice : base.voice
    }

    /// Whether any part of the ghost mode is on.
    public var isGhost: Bool {
        return self.hideRead || self.hideOnline || self.hideTyping || self.hideStories
    }

    /// The settings with every part of the ghost mode switched together.
    public func withGhost(_ value: Bool) -> LuxSettings {
        var result = self
        result.hideRead = value
        result.hideOnline = value
        result.hideTyping = value
        result.hideStories = value
        return result
    }

    /// The side of the picture of a video message, a multiple of sixteen as the encoder wants it.
    public var roundVideoSide: Int {
        return max(240, min(640, Int(self.roundSide))) / 16 * 16
    }

    /// Bits per second for the picture of a video message. Telegram takes a circle up to 12 MB, and a whole minute has to
    /// fit there; a square goes as an ordinary video.
    public func roundVideoBitrate(side: Int) -> Int {
        let chosen = Int(self.roundBitrate) * 1000
        let standard = max(1_000_000, 1_200_000 * side * side / (480 * 480))
        return max(500_000, min(self.roundSquare ? 8_000_000 : 1_400_000, chosen == 0 ? standard : chosen))
    }

    /// The settings in force now, from any thread.
    public static var current: LuxSettings {
        return LuxSettingsStore.shared.current
    }
}

/// The one copy of the settings. Read from any thread, `signal` tells the interface about every change.
public final class LuxSettingsStore {
    public static let shared = LuxSettingsStore()

    private static let key = "luxgram-settings"

    private let defaults: UserDefaults
    private let value: Atomic<LuxSettings>
    private let promise: ValuePromise<LuxSettings>

    private init() {
        self.defaults = LuxSettingsStore.groupDefaults() ?? UserDefaults.standard
        var settings = LuxSettings()
        if let data = self.defaults.data(forKey: LuxSettingsStore.key), let stored = try? JSONDecoder().decode(LuxSettings.self, from: data) {
            settings = stored
        }
        self.value = Atomic<LuxSettings>(value: settings)
        self.promise = ValuePromise<LuxSettings>(settings, ignoreRepeated: true)
    }

    /// The defaults the app and its extensions share. An extension's identifier is the app's with one more part.
    private static func groupDefaults() -> UserDefaults? {
        guard var identifier = Bundle.main.bundleIdentifier else {
            return nil
        }
        if Bundle.main.bundleURL.pathExtension == "appex", let dot = identifier.lastIndex(of: ".") {
            identifier = String(identifier[..<dot])
        }
        return UserDefaults(suiteName: "group.\(identifier)")
    }

    public var current: LuxSettings {
        return self.value.with { $0 }
    }

    public var signal: Signal<LuxSettings, NoError> {
        return self.promise.get()
    }

    public func update(_ f: (LuxSettings) -> LuxSettings) {
        let updated = self.value.modify(f)
        if let data = try? JSONEncoder().encode(updated) {
            self.defaults.set(data, forKey: LuxSettingsStore.key)
        }
        self.promise.set(updated)
    }
}
