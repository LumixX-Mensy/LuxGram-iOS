import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext

/// One of the ten looks of LuxGram: a theme of Telegram, its colors and the picture in the chats.
struct LuxStyle {
    let en: String
    let ru: String
    let base: PresentationBuiltinThemeReference
    /// Without a color of its own the style is the theme of Telegram as it is.
    let accent: UInt32?
    /// The colors of the messages, from the top of the screen to the bottom. One's own ones go into the theme.
    let outgoing: [UInt32]
    let incoming: UInt32
    let scene: LuxScene
    let background: [UInt32]

    init(en: String, ru: String, base: PresentationBuiltinThemeReference, accent: UInt32? = nil, outgoing: [UInt32], incoming: UInt32, scene: LuxScene = .plain, background: [UInt32]) {
        self.en = en
        self.ru = ru
        self.base = base
        self.accent = accent
        self.outgoing = outgoing
        self.incoming = incoming
        self.scene = scene
        self.background = background
    }

    func title(_ strings: PresentationStrings) -> String {
        return luxString(strings, en: self.en, ru: self.ru)
    }
}

/// The order is the one of the phone and the computer versions: the number of a style is what the settings keep.
let luxStyles: [LuxStyle] = [
    LuxStyle(en: "Classic", ru: "Классика", base: .dayClassic, outgoing: [0xE3FEE0], incoming: 0xFFFFFF, background: [0xFFDBDDBB, 0xFF6BA587, 0xFFD5D88D, 0xFF88B884]),
    LuxStyle(en: "Bright day", ru: "Светлый день", base: .day, outgoing: [0x5CA0F0, 0x4C91DF], incoming: 0xEBEEF4, background: [0xFFFFFFFF, 0xFFEFF3F8]),
    LuxStyle(en: "Night", ru: "Ночь", base: .night, accent: 0x3F7DF2, outgoing: [0x258DE5, 0x8146D7], incoming: 0x2A2D31, background: [0xFF0D0E17, 0xFF181C28]),
    LuxStyle(en: "Dark blue", ru: "Тёмно-синий", base: .nightAccent, outgoing: [0x3E6FA8], incoming: 0x223040, background: [0xFF0E141A, 0xFF172431]),
    LuxStyle(en: "Arctic", ru: "Арктика", base: .day, accent: 0x2F7FD6, outgoing: [0x6CA1EB], incoming: 0xFFFFFF, background: [0xFFE0E7ED, 0xFFBED7F3]),
    LuxStyle(en: "Hacker", ru: "Хакер", base: .nightAccent, accent: 0x22E05A, outgoing: [0x0F8A32, 0x0A5A1E], incoming: 0x0C1F10, scene: .matrix, background: [0xFF010401, 0xFF052410]),
    LuxStyle(en: "Snowfall", ru: "Снежок", base: .nightAccent, accent: 0x6CC2FF, outgoing: [0x5CB8F2, 0x3E86D8], incoming: 0x1D3A5A, scene: .winter, background: [0xFF0A1B33, 0xFF5B93C2]),
    LuxStyle(en: "Sunset", ru: "Закат", base: .day, accent: 0xE8551C, outgoing: [0xFF8A3D, 0xEE3F78], incoming: 0xFFF6EE, scene: .sunset, background: [0xFFFFD3A6, 0xFFF58FA6]),
    LuxStyle(en: "GTA 6", ru: "GTA 6", base: .nightAccent, accent: 0xFF7ABB, outgoing: [0xFF8A45, 0xFF3D8F], incoming: 0x35124F, scene: .vice, background: [0xFF180A3A, 0xFFFF5E78]),
    LuxStyle(en: "Liquid glass", ru: "Жидкое стекло", base: .nightAccent, accent: 0x8FA8FF, outgoing: [0x2FA4FF, 0x0A74FF], incoming: 0x4A4470, scene: .glass, background: [0xFF0B2A6B, 0xFF5B1F63])
]

/// Whether snow falls over the app in the style with this number.
func luxStyleSnows(_ index: Int32) -> Bool {
    guard luxStyles.indices.contains(Int(index)) else {
        return false
    }
    return luxStyles[Int(index)].scene == .winter
}

/// The pictures are drawn anew after a change of this number.
private let luxSceneVersion: Int64 = 1

/// Switches the app to a style. It goes the way of Telegram's own themes, so everything that follows a theme follows it.
func luxApplyStyle(context: AccountContext, index: Int) {
    guard luxStyles.indices.contains(index) else {
        return
    }
    let style = luxStyles[index]
    LuxSettingsStore.shared.update { settings in
        var settings = settings
        settings.style = Int32(index)
        return settings
    }

    let bounds = UIScreen.main.bounds.size
    let size = CGSize(width: min(bounds.width, bounds.height), height: max(bounds.width, bounds.height))
    let scale = UIScreen.main.scale
    let accountManager = context.sharedContext.accountManager
    Queue.concurrentDefaultQueue().async {
        let wallpaper = luxWallpaper(context: context, index: index, size: size, scale: scale)
        let _ = updatePresentationThemeSettingsInteractively(accountManager: accountManager, { current in
            var current = current
            let reference: PresentationThemeReference = .builtin(style.base)
            let accent = style.accent.map { color -> PresentationThemeAccentColor in
                return PresentationThemeAccentColor(index: 7000 + Int32(index), baseColor: .custom, accentColor: color, bubbleColors: style.outgoing, wallpaper: wallpaper)
            }
            current.theme = reference
            current.themeSpecificAccentColors[reference.index] = accent
            current.themeSpecificChatWallpapers[coloredThemeIndex(reference: reference, accentColor: accent)] = wallpaper
            current.chatBubbleSettings.bubbleMode = true
            // A style chosen by hand stays day and night.
            current.automaticThemeSwitchSetting.force = false
            current.automaticThemeSwitchSetting.trigger = .explicitNone
            return current
        }).start()
    }
}

private func luxWallpaper(context: AccountContext, index: Int, size: CGSize, scale: CGFloat) -> TelegramWallpaper? {
    let style = luxStyles[index]
    if style.accent == nil {
        return nil
    }
    if case .plain = style.scene {
        return .gradient(TelegramWallpaper.Gradient(id: nil, colors: style.background.map { $0 & 0xffffff }, settings: WallpaperSettings()))
    }

    let image = luxSceneImage(style, size: size, scale: scale)
    let previewSize = CGSize(width: floor(size.width * 0.5), height: floor(size.height * 0.5))
    guard let data = image.jpegData(compressionQuality: 0.9), let preview = generateScaledImage(image: image, size: previewSize, scale: 1.0), let previewData = preview.jpegData(compressionQuality: 0.6) else {
        return nil
    }

    // The same names every time: going through the styles does not fill the storage with copies.
    let name = 0x4C757800 + luxSceneVersion * 1000 + Int64(index) * 10
    let store: (Int64, Data) -> LocalFileMediaResource = { fileId, data in
        let resource = LocalFileMediaResource(fileId: fileId)
        context.sharedContext.accountManager.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: true)
        context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: true)
        return resource
    }
    let previewResource = store(name, previewData)
    let resource = store(name + 1, data)
    return .image([
        TelegramMediaImageRepresentation(dimensions: PixelDimensions(previewSize), resource: previewResource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false),
        TelegramMediaImageRepresentation(dimensions: PixelDimensions(CGSize(width: size.width * scale, height: size.height * scale)), resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)
    ], WallpaperSettings())
}
