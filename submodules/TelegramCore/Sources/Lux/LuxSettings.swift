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
    /// Before the first story of others: unnoticed or as usual.
    public var storiesAsk: Bool = false
    /// Chats with a ghost mode of their own, see `LuxChatRules.swift`.
    public var chatGhost: [String: Int32] = [:]

    // Messages.
    public var keepDeleted: Bool = true
    public var keepEdits: Bool = true
    public var deletedMark: String = "🗑"
    public var allowCopying: Bool = true
    public var cleanFiles: Bool = true
    /// Telegram's connection as it was before December 2026. Read when an account starts, so a change needs a restart.
    public var oldNetwork: Bool = true
    public var askBeforeCall: Bool = false
    /// Now and then iOS lets the closed app look for new messages, see `LuxRefresh`.
    public var watch: Bool = true
    public var hiddenMenuItems: [String] = []

    // Appearance.
    public var style: Int32 = 0
    public var snow: Bool = true
    /// Santa brings another account in his sleigh.
    public var sleigh: Bool = true
    public var hidePhone: Bool = false
    public var folderTags: Bool = false
    /// Moving pictures behind everything, zero is none. See `LuxMotion`.
    public var motion: Int32 = 0
    /// Plain panels in place of the glass of iOS 26, for those who find it hard to read.
    public var noGlass: Bool = false
    /// The family of the font, empty for the one of the phone.
    public var font: String = ""

    // Video messages.
    public var roundSquare: Bool = false
    public var roundInfo: Bool = true
    public var roundExposure: Bool = true
    public var roundSide: Int32 = 480
    public var roundBitrate: Int32 = 0
    public var roundFps: Int32 = 30
    public var roundSteady: Bool = true
    public var roundZoom: Bool = true
    public var roundRear: Bool = false
    /// A button that takes a ready video for a video message.
    public var roundFromGallery: Bool = true

    // Voice and video messages: who speaks in them, zero is the user's own voice.
    public var voice: Int32 = 0

    // Ghost mode: what goes out by itself.
    /// 0: with sound, 1: without sound in the ghost mode, 2: always without.
    public var silent: Int32 = 0
    /// An answer tells the server that the chat is read.
    public var readAfterSend: Bool = true

    // Deleted messages.
    /// See `luxMarkColors`, zero is the color of the time.
    public var markColor: Int32 = 0
    public var deletedFaded: Bool = false

    // Photos and videos that disappear after viewing.
    public var keepOnce: Bool = true
    public var burnOnce: Bool = false
    public var saveOnce: Bool = false

    // Filters.
    public var hideAds: Bool = true
    public var filtersOn: Bool = false
    public var filtersInChats: Bool = false
    public var filtersIgnoreCase: Bool = true
    public var filters: [String] = []

    // General.
    public var showId: Bool = false
    public var exactNumbers: Bool = false
    public var seconds: Bool = false
    public var onlySpeaker: Bool = false
    /// A swipe in the archive does not return a chat, the menu of the chat still does.
    public var keepArchived: Bool = false

    // The main screen.
    /// Zero is a square, a hundred is a circle.
    public var avatarCorners: Int32 = 100
    public var noStories: Bool = false
    public var noWriteButton: Bool = false
    public var noAllChats: Bool = false
    public var noTabCounters: Bool = false
    public var noTabsBar: Bool = false
    public var noTails: Bool = false
    /// The sign of LuxGram next to the names of others who have it, see `LuxBadge`.
    public var showBadges: Bool = true
    /// See `LuxTabs`. Empty while the tabs are the ones of Telegram.
    public var tabs: [String] = []

    // Chats.
    /// In percent of what Telegram shows.
    public var stickerSize: Int32 = 100
    public var noStickerTime: Bool = false
    public var moreStickers: Bool = false
    public var editedIcon: Bool = false
    public var noReactions: Bool = false
    public var noShare: Bool = false
    public var noGreeting: Bool = false
    public var mentionComma: Bool = false
    public var scrollHidesKeyboard: Bool = false
    public var noSendAs: Bool = false
    /// 0: a reaction, 1: nothing, 2: a reply, 3: the text is copied, 4: an own message is edited.
    public var doubleTap: Int32 = 0
    public var noSwipeReply: Bool = false
    public var noNextChannel: Bool = false

    // Photos and videos.
    public var noGalleryCamera: Bool = true
    /// Photos go as files and videos as they were shot, nothing is compressed.
    public var sendOriginal: Bool = true
    /// The largest side of a photo in the viewer, zero is what Telegram takes.
    public var photoSide: Int32 = 0
    /// In seconds.
    public var seekStep: Int32 = 15

    // What others and the servers get to know.
    /// The name of the phone in the list of sessions, empty for the real one. A change needs a restart.
    public var deviceName: String = ""
    public var deviceSystem: String = ""
    public var otherPlace: Bool = false
    public var otherLatitude: Double = 0.0
    public var otherLongitude: Double = 0.0
    /// The addresses of proxies are asked for over HTTPS.
    public var privateDns: Bool = false
    /// Empty for the usual server, see `LuxDns`.
    public var dnsServer: String = ""

    // What Telegram sells.
    /// More folders than the account may have, as far as the server lets them be.
    public var moreFolders: Bool = true
    /// The app behaves as if the account had Premium, the server still knows the truth.
    public var showPremium: Bool = false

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
        self.storiesAsk = try values.decodeIfPresent(Bool.self, forKey: .storiesAsk) ?? base.storiesAsk
        self.keepArchived = try values.decodeIfPresent(Bool.self, forKey: .keepArchived) ?? base.keepArchived
        self.chatGhost = try values.decodeIfPresent([String: Int32].self, forKey: .chatGhost) ?? base.chatGhost
        self.motion = try values.decodeIfPresent(Int32.self, forKey: .motion) ?? base.motion
        self.noGlass = try values.decodeIfPresent(Bool.self, forKey: .noGlass) ?? base.noGlass
        self.font = try values.decodeIfPresent(String.self, forKey: .font) ?? base.font
        self.roundFromGallery = try values.decodeIfPresent(Bool.self, forKey: .roundFromGallery) ?? base.roundFromGallery
        self.deviceName = try values.decodeIfPresent(String.self, forKey: .deviceName) ?? base.deviceName
        self.deviceSystem = try values.decodeIfPresent(String.self, forKey: .deviceSystem) ?? base.deviceSystem
        self.otherPlace = try values.decodeIfPresent(Bool.self, forKey: .otherPlace) ?? base.otherPlace
        self.otherLatitude = try values.decodeIfPresent(Double.self, forKey: .otherLatitude) ?? base.otherLatitude
        self.otherLongitude = try values.decodeIfPresent(Double.self, forKey: .otherLongitude) ?? base.otherLongitude
        self.privateDns = try values.decodeIfPresent(Bool.self, forKey: .privateDns) ?? base.privateDns
        self.dnsServer = try values.decodeIfPresent(String.self, forKey: .dnsServer) ?? base.dnsServer
        self.moreFolders = try values.decodeIfPresent(Bool.self, forKey: .moreFolders) ?? base.moreFolders
        self.showPremium = try values.decodeIfPresent(Bool.self, forKey: .showPremium) ?? base.showPremium
        self.keepDeleted = try values.decodeIfPresent(Bool.self, forKey: .keepDeleted) ?? base.keepDeleted
        self.keepEdits = try values.decodeIfPresent(Bool.self, forKey: .keepEdits) ?? base.keepEdits
        self.deletedMark = try values.decodeIfPresent(String.self, forKey: .deletedMark) ?? base.deletedMark
        self.allowCopying = try values.decodeIfPresent(Bool.self, forKey: .allowCopying) ?? base.allowCopying
        self.cleanFiles = try values.decodeIfPresent(Bool.self, forKey: .cleanFiles) ?? base.cleanFiles
        self.oldNetwork = try values.decodeIfPresent(Bool.self, forKey: .oldNetwork) ?? base.oldNetwork
        self.tabs = try values.decodeIfPresent([String].self, forKey: .tabs) ?? base.tabs
        self.showBadges = try values.decodeIfPresent(Bool.self, forKey: .showBadges) ?? base.showBadges
        self.watch = try values.decodeIfPresent(Bool.self, forKey: .watch) ?? base.watch
        self.askBeforeCall = try values.decodeIfPresent(Bool.self, forKey: .askBeforeCall) ?? base.askBeforeCall
        self.hiddenMenuItems = try values.decodeIfPresent([String].self, forKey: .hiddenMenuItems) ?? base.hiddenMenuItems
        self.style = try values.decodeIfPresent(Int32.self, forKey: .style) ?? base.style
        self.snow = try values.decodeIfPresent(Bool.self, forKey: .snow) ?? base.snow
        self.sleigh = try values.decodeIfPresent(Bool.self, forKey: .sleigh) ?? base.sleigh
        self.hidePhone = try values.decodeIfPresent(Bool.self, forKey: .hidePhone) ?? base.hidePhone
        self.folderTags = try values.decodeIfPresent(Bool.self, forKey: .folderTags) ?? base.folderTags
        self.roundSquare = try values.decodeIfPresent(Bool.self, forKey: .roundSquare) ?? base.roundSquare
        self.roundInfo = try values.decodeIfPresent(Bool.self, forKey: .roundInfo) ?? base.roundInfo
        self.roundExposure = try values.decodeIfPresent(Bool.self, forKey: .roundExposure) ?? base.roundExposure
        self.roundSide = try values.decodeIfPresent(Int32.self, forKey: .roundSide) ?? base.roundSide
        self.roundBitrate = try values.decodeIfPresent(Int32.self, forKey: .roundBitrate) ?? base.roundBitrate
        self.roundFps = try values.decodeIfPresent(Int32.self, forKey: .roundFps) ?? base.roundFps
        self.roundSteady = try values.decodeIfPresent(Bool.self, forKey: .roundSteady) ?? base.roundSteady
        self.roundZoom = try values.decodeIfPresent(Bool.self, forKey: .roundZoom) ?? base.roundZoom
        self.roundRear = try values.decodeIfPresent(Bool.self, forKey: .roundRear) ?? base.roundRear
        let voice = try values.decodeIfPresent(Int32.self, forKey: .voice) ?? base.voice
        self.voice = (0 ... 5).contains(voice) ? voice : base.voice
        self.silent = try values.decodeIfPresent(Int32.self, forKey: .silent) ?? base.silent
        self.readAfterSend = try values.decodeIfPresent(Bool.self, forKey: .readAfterSend) ?? base.readAfterSend
        self.markColor = try values.decodeIfPresent(Int32.self, forKey: .markColor) ?? base.markColor
        self.deletedFaded = try values.decodeIfPresent(Bool.self, forKey: .deletedFaded) ?? base.deletedFaded
        self.keepOnce = try values.decodeIfPresent(Bool.self, forKey: .keepOnce) ?? base.keepOnce
        self.burnOnce = try values.decodeIfPresent(Bool.self, forKey: .burnOnce) ?? base.burnOnce
        self.saveOnce = try values.decodeIfPresent(Bool.self, forKey: .saveOnce) ?? base.saveOnce
        self.hideAds = try values.decodeIfPresent(Bool.self, forKey: .hideAds) ?? base.hideAds
        self.filtersOn = try values.decodeIfPresent(Bool.self, forKey: .filtersOn) ?? base.filtersOn
        self.filtersInChats = try values.decodeIfPresent(Bool.self, forKey: .filtersInChats) ?? base.filtersInChats
        self.filtersIgnoreCase = try values.decodeIfPresent(Bool.self, forKey: .filtersIgnoreCase) ?? base.filtersIgnoreCase
        self.filters = try values.decodeIfPresent([String].self, forKey: .filters) ?? base.filters
        self.showId = try values.decodeIfPresent(Bool.self, forKey: .showId) ?? base.showId
        self.exactNumbers = try values.decodeIfPresent(Bool.self, forKey: .exactNumbers) ?? base.exactNumbers
        self.seconds = try values.decodeIfPresent(Bool.self, forKey: .seconds) ?? base.seconds
        self.onlySpeaker = try values.decodeIfPresent(Bool.self, forKey: .onlySpeaker) ?? base.onlySpeaker
        self.avatarCorners = try values.decodeIfPresent(Int32.self, forKey: .avatarCorners) ?? base.avatarCorners
        self.noStories = try values.decodeIfPresent(Bool.self, forKey: .noStories) ?? base.noStories
        self.noWriteButton = try values.decodeIfPresent(Bool.self, forKey: .noWriteButton) ?? base.noWriteButton
        self.noAllChats = try values.decodeIfPresent(Bool.self, forKey: .noAllChats) ?? base.noAllChats
        self.noTabCounters = try values.decodeIfPresent(Bool.self, forKey: .noTabCounters) ?? base.noTabCounters
        self.noTabsBar = try values.decodeIfPresent(Bool.self, forKey: .noTabsBar) ?? base.noTabsBar
        self.noTails = try values.decodeIfPresent(Bool.self, forKey: .noTails) ?? base.noTails
        self.stickerSize = try values.decodeIfPresent(Int32.self, forKey: .stickerSize) ?? base.stickerSize
        self.noStickerTime = try values.decodeIfPresent(Bool.self, forKey: .noStickerTime) ?? base.noStickerTime
        self.moreStickers = try values.decodeIfPresent(Bool.self, forKey: .moreStickers) ?? base.moreStickers
        self.editedIcon = try values.decodeIfPresent(Bool.self, forKey: .editedIcon) ?? base.editedIcon
        self.noReactions = try values.decodeIfPresent(Bool.self, forKey: .noReactions) ?? base.noReactions
        self.noShare = try values.decodeIfPresent(Bool.self, forKey: .noShare) ?? base.noShare
        self.noGreeting = try values.decodeIfPresent(Bool.self, forKey: .noGreeting) ?? base.noGreeting
        self.mentionComma = try values.decodeIfPresent(Bool.self, forKey: .mentionComma) ?? base.mentionComma
        self.scrollHidesKeyboard = try values.decodeIfPresent(Bool.self, forKey: .scrollHidesKeyboard) ?? base.scrollHidesKeyboard
        self.noSendAs = try values.decodeIfPresent(Bool.self, forKey: .noSendAs) ?? base.noSendAs
        self.doubleTap = try values.decodeIfPresent(Int32.self, forKey: .doubleTap) ?? base.doubleTap
        self.noSwipeReply = try values.decodeIfPresent(Bool.self, forKey: .noSwipeReply) ?? base.noSwipeReply
        self.noNextChannel = try values.decodeIfPresent(Bool.self, forKey: .noNextChannel) ?? base.noNextChannel
        self.noGalleryCamera = try values.decodeIfPresent(Bool.self, forKey: .noGalleryCamera) ?? base.noGalleryCamera
        self.seekStep = try values.decodeIfPresent(Int32.self, forKey: .seekStep) ?? base.seekStep
        self.sendOriginal = try values.decodeIfPresent(Bool.self, forKey: .sendOriginal) ?? base.sendOriginal
        self.photoSide = try values.decodeIfPresent(Int32.self, forKey: .photoSide) ?? base.photoSide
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

    /// Whether a message goes without a sound on the other side.
    public var sendsSilently: Bool {
        return self.silent == 2 || (self.silent == 1 && self.isGhost)
    }

    /// The color of the mark of deleted messages, nil when it is the one of the time.
    public var markColorValue: UInt32? {
        let colors: [UInt32] = [0xFF3B30, 0xFF9500, 0xFF2D75, 0xAF52DE, 0x2F7CF6, 0xB3261E, 0x5856D6]
        let index = Int(self.markColor) - 1
        return colors.indices.contains(index) ? colors[index] : nil
    }

    /// Whether avatars keep the shape Telegram gives them.
    public var hasRoundAvatars: Bool {
        return self.avatarCorners >= 100
    }

    /// The radius of the corners of an avatar with this side.
    public func avatarRadius(side: Double) -> Double {
        return (side * 0.5 * Double(max(0, min(100, self.avatarCorners))) / 100.0).rounded(.down)
    }

    /// How large stickers are, one is the size of Telegram.
    public var stickerScale: Double {
        return Double(max(50, min(140, self.stickerSize))) / 100.0
    }

    /// How far a double tap moves a video, in seconds.
    public var seekSeconds: Double {
        return Double(max(1, min(60, self.seekStep)))
    }

    /// The largest circle Telegram keeps, in pixels and in bytes: under 10 MB a file goes in small parts, like Telegram's own circles. A square goes as an ordinary video and has no such limit.
    public static let circleSide = 640
    public static let circleBytes: Int64 = 19 * 512 * 1024

    /// The side of the picture of a video message.
    public var roundVideoSide: Int {
        return max(240, min(self.roundSquare ? 2160 : LuxSettings.circleSide, Int(self.roundSide))) / 2 * 2
    }

    /// In 4K the encoder of a phone keeps up with thirty frames only.
    public var roundVideoFps: Int {
        return self.roundVideoSide > 1080 ? 30 : (self.roundFps >= 60 ? 60 : 30)
    }

    /// Bits per second for the picture of a video message. Zero in the settings is "like the camera" for a square and,
    /// for a circle, what lets most of them go without being written again.
    public func roundVideoBitrate(side: Int) -> Int {
        if self.roundBitrate > 0 {
            return max(500_000, min(50_000_000, Int(self.roundBitrate) * 1000))
        }
        let isFast = self.roundVideoFps == 60
        if !self.roundSquare {
            return max(1_000_000, 1_200_000 * side * side / (480 * 480)) * (isFast ? 5 : 4) / 4
        }
        if side > 1080 {
            return 50_000_000
        } else if side > 720 {
            return isFast ? 20_000_000 : 14_000_000
        } else if side > 480 {
            return isFast ? 10_000_000 : 7_000_000
        } else {
            return isFast ? 5_000_000 : 3_500_000
        }
    }

    /// The same for a video that is written again before it goes: a circle has to fit into what Telegram takes.
    public func roundVideoBitrate(side: Int, duration: Double) -> Int {
        let bitrate = self.roundVideoBitrate(side: side)
        if self.roundSquare {
            return bitrate
        }
        let fitting = Double(LuxSettings.circleBytes) * 8.0 * 0.92 / max(1.0, duration) - 70_000.0
        return max(300_000, min(bitrate, Int(fitting)))
    }

    /// The settings in force now, from any thread.
    public static var current: LuxSettings {
        return LuxSettingsStore.shared.current
    }
}

private struct LuxSettingsFile: Codable {
    let luxgram: Int
    let settings: LuxSettings
}

/// The same, closed with a password.
private struct LuxSealedFile: Codable {
    let luxgram: Int
    let sealed: LuxSealed
}

/// The one copy of the settings. Read from any thread, `signal` tells the interface about every change.
public final class LuxSettingsStore {
    public static let shared = LuxSettingsStore()

    private static let key = "luxgram-settings"

    private let defaults: UserDefaults
    private let value: Atomic<LuxSettings>
    private let promise: ValuePromise<LuxSettings>

    private init() {
        self.defaults = LuxSettingsStore.sharedDefaults()
        var settings = LuxSettings()
        if let data = self.defaults.data(forKey: LuxSettingsStore.key), let stored = try? JSONDecoder().decode(LuxSettings.self, from: data) {
            settings = stored
        }
        self.value = Atomic<LuxSettings>(value: settings)
        self.promise = ValuePromise<LuxSettings>(settings, ignoreRepeated: true)
    }

    static func sharedDefaults() -> UserDefaults {
        return LuxSettingsStore.groupDefaults() ?? UserDefaults.standard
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

    /// The settings as a file for another phone. The style and the words of the filters are in it, chats and accounts are not.
    public func exportedData() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var settings = self.current
        // Which chats these are is nobody else's business.
        settings.chatGhost = [:]
        return try? encoder.encode(LuxSettingsFile(luxgram: 1, settings: settings))
    }

    /// A copy for oneself: everything is in it, and without the password nothing can be read.
    public func exportedData(password: String) -> Data? {
        guard let data = try? JSONEncoder().encode(LuxSettingsFile(luxgram: 1, settings: self.current)), let sealed = LuxSecret.seal(data, password: password) else {
            return nil
        }
        return try? JSONEncoder().encode(LuxSealedFile(luxgram: 2, sealed: sealed))
    }

    /// Whether the file is one made by `exportedData(password:)`.
    public static func isSealed(_ data: Data) -> Bool {
        return (try? JSONDecoder().decode(LuxSealedFile.self, from: data)) != nil
    }

    /// False for a wrong password too.
    public func restore(from data: Data, password: String) -> Bool {
        guard let file = try? JSONDecoder().decode(LuxSealedFile.self, from: data), let opened = LuxSecret.open(file.sealed, password: password) else {
            return false
        }
        guard let settings = (try? JSONDecoder().decode(LuxSettingsFile.self, from: opened))?.settings else {
            return false
        }
        self.update { _ in
            return settings
        }
        return true
    }

    /// Takes the settings from a file made by `exportedData`. False when it is some other file.
    public func restore(from data: Data) -> Bool {
        guard let file = try? JSONDecoder().decode(LuxSettingsFile.self, from: data), file.luxgram >= 1 else {
            return false
        }
        self.update { current in
            var settings = file.settings
            settings.chatGhost = current.chatGhost
            return settings
        }
        return true
    }

    public func update(_ f: (LuxSettings) -> LuxSettings) {
        let updated = self.value.modify(f)
        if let data = try? JSONEncoder().encode(updated) {
            self.defaults.set(data, forKey: LuxSettingsStore.key)
        }
        self.promise.set(updated)
    }
}
