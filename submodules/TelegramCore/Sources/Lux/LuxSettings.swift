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
    public var disableLiquidGlass: Bool = false
    public var animatedTheme: Int32 = 0

    // Login tracking.
    public var lastLoginTimestamp: Double = 0

    // Video messages.
    public var roundSquare: Bool = false
    public var roundInfo: Bool = true
    public var roundExposure: Bool = true
    public var roundSide: Int32 = 480
    public var roundBitrate: Int32 = 0
    public var roundFromGallery: Bool = true

    // Premium & limits.
    public var localPremium: Bool = false
    public var bypassFolderLimit: Bool = false

    // View once.
    public var bypassViewOnce: Bool = false

    // Editing.
    public var doubleTapEdit: Bool = false

    // Device.
    public var spoofDevice: String = ""
    public var spoofSystemVersion: String = ""

    // Location.
    public var spoofLocationEnabled: Bool = false
    public var spoofLatitude: Double = 0
    public var spoofLongitude: Double = 0

    // Chat passwords.
    public var chatPasscodes: [String: String] = [:]

    // Per-user ghost mode — peer ID to ghost flags bitmask (1=read, 2=online, 4=typing, 8=stories).
    public var perChatGhost: [String: Int32] = [:]

    // Voice.
    public var voicePitchShift: Float = 1.0

    // Translation.
    public var translationEnabled: Bool = true
    public var translationLanguage: String = ""

    // Fonts.
    public var customFontName: String = ""

    // DNS.
    public var dnsOverHttps: Bool = false
    public var customDnsServer: String = ""

    // Photo quality.
    public var sendPhotosLossless: Bool = false

    // PiP.
    public var pipEnabled: Bool = true

    // Per-chat retention (peer ID → hours, 0 = no auto-delete).
    public var chatRetention: [String: Int32] = [:]

    // Encrypted backup passphrase (empty = not set).
    public var backupPassphrase: String = ""

    // Tab bar: order and visibility. Identifiers: "contacts", "calls", "chats", "settings".
    // Empty array = default order. Hidden tabs won't appear.
    public var tabOrder: [String] = ["contacts", "calls", "chats", "settings"]
    public var hiddenTabs: [String] = []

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
        self.disableLiquidGlass = try values.decodeIfPresent(Bool.self, forKey: .disableLiquidGlass) ?? base.disableLiquidGlass
        self.animatedTheme = try values.decodeIfPresent(Int32.self, forKey: .animatedTheme) ?? base.animatedTheme
        self.lastLoginTimestamp = try values.decodeIfPresent(Double.self, forKey: .lastLoginTimestamp) ?? base.lastLoginTimestamp
        self.roundSquare = try values.decodeIfPresent(Bool.self, forKey: .roundSquare) ?? base.roundSquare
        self.roundInfo = try values.decodeIfPresent(Bool.self, forKey: .roundInfo) ?? base.roundInfo
        self.roundExposure = try values.decodeIfPresent(Bool.self, forKey: .roundExposure) ?? base.roundExposure
        self.roundSide = try values.decodeIfPresent(Int32.self, forKey: .roundSide) ?? base.roundSide
        self.roundBitrate = try values.decodeIfPresent(Int32.self, forKey: .roundBitrate) ?? base.roundBitrate
        self.roundFromGallery = try values.decodeIfPresent(Bool.self, forKey: .roundFromGallery) ?? base.roundFromGallery
        self.localPremium = try values.decodeIfPresent(Bool.self, forKey: .localPremium) ?? base.localPremium
        self.bypassFolderLimit = try values.decodeIfPresent(Bool.self, forKey: .bypassFolderLimit) ?? base.bypassFolderLimit
        self.bypassViewOnce = try values.decodeIfPresent(Bool.self, forKey: .bypassViewOnce) ?? base.bypassViewOnce
        self.doubleTapEdit = try values.decodeIfPresent(Bool.self, forKey: .doubleTapEdit) ?? base.doubleTapEdit
        self.spoofDevice = try values.decodeIfPresent(String.self, forKey: .spoofDevice) ?? base.spoofDevice
        self.spoofSystemVersion = try values.decodeIfPresent(String.self, forKey: .spoofSystemVersion) ?? base.spoofSystemVersion
        self.spoofLocationEnabled = try values.decodeIfPresent(Bool.self, forKey: .spoofLocationEnabled) ?? base.spoofLocationEnabled
        self.spoofLatitude = try values.decodeIfPresent(Double.self, forKey: .spoofLatitude) ?? base.spoofLatitude
        self.spoofLongitude = try values.decodeIfPresent(Double.self, forKey: .spoofLongitude) ?? base.spoofLongitude
        self.chatPasscodes = try values.decodeIfPresent([String: String].self, forKey: .chatPasscodes) ?? base.chatPasscodes
        self.perChatGhost = try values.decodeIfPresent([String: Int32].self, forKey: .perChatGhost) ?? base.perChatGhost
        self.voicePitchShift = try values.decodeIfPresent(Float.self, forKey: .voicePitchShift) ?? base.voicePitchShift
        self.translationEnabled = try values.decodeIfPresent(Bool.self, forKey: .translationEnabled) ?? base.translationEnabled
        self.translationLanguage = try values.decodeIfPresent(String.self, forKey: .translationLanguage) ?? base.translationLanguage
        self.customFontName = try values.decodeIfPresent(String.self, forKey: .customFontName) ?? base.customFontName
        self.dnsOverHttps = try values.decodeIfPresent(Bool.self, forKey: .dnsOverHttps) ?? base.dnsOverHttps
        self.customDnsServer = try values.decodeIfPresent(String.self, forKey: .customDnsServer) ?? base.customDnsServer
        self.sendPhotosLossless = try values.decodeIfPresent(Bool.self, forKey: .sendPhotosLossless) ?? base.sendPhotosLossless
        self.pipEnabled = try values.decodeIfPresent(Bool.self, forKey: .pipEnabled) ?? base.pipEnabled
        self.chatRetention = try values.decodeIfPresent([String: Int32].self, forKey: .chatRetention) ?? base.chatRetention
        self.backupPassphrase = try values.decodeIfPresent(String.self, forKey: .backupPassphrase) ?? base.backupPassphrase
        self.tabOrder = try values.decodeIfPresent([String].self, forKey: .tabOrder) ?? base.tabOrder
        self.hiddenTabs = try values.decodeIfPresent([String].self, forKey: .hiddenTabs) ?? base.hiddenTabs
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

    public var lastLoginFormatted: String {
        guard self.lastLoginTimestamp > 0 else {
            return "—"
        }
        let date = Date(timeIntervalSince1970: self.lastLoginTimestamp)
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm:ss.SSS"
        return formatter.string(from: date)
    }

    public func ghostFlags(for peerId: Int64) -> (hideRead: Bool, hideOnline: Bool, hideTyping: Bool, hideStories: Bool) {
        let key = String(peerId)
        if let mask = self.perChatGhost[key] {
            return (mask & 1 != 0, mask & 2 != 0, mask & 4 != 0, mask & 8 != 0)
        }
        return (self.hideRead, self.hideOnline, self.hideTyping, self.hideStories)
    }

    public var effectiveDeviceModel: String {
        return self.spoofDevice.isEmpty ? "" : self.spoofDevice
    }

    public var effectiveSystemVersion: String {
        return self.spoofSystemVersion.isEmpty ? "" : self.spoofSystemVersion
    }

    public func passcode(for peerId: Int64) -> String? {
        let key = String(peerId)
        return self.chatPasscodes[key]
    }

    public func retentionHours(for peerId: Int64) -> Int32 {
        let key = String(peerId)
        return self.chatRetention[key] ?? 0
    }

    public static func recordLogin() {
        LuxSettingsStore.shared.update { settings in
            var settings = settings
            settings.lastLoginTimestamp = Date().timeIntervalSince1970
            return settings
        }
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
