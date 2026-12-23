import Foundation

/// A phrase of LuxGram's own: in Russian for those who read Telegram in Russian, in English for the rest.
public func luxString(_ strings: PresentationStrings, en: String, ru: String) -> String {
    return strings.baseLanguageCode.lowercased().hasPrefix("ru") ? ru : en
}

/// Who can speak in voice and video messages, see `LuxSettings.voice`. Zero is the user's own voice.
public let luxVoices: [Int32] = [0, 1, 2, 3, 4, 5]

public func luxVoiceName(_ voice: Int32, strings: PresentationStrings) -> String {
    switch voice {
    case 1:
        return luxString(strings, en: "Child", ru: "Ребёнок")
    case 2:
        return luxString(strings, en: "Girl", ru: "Девушка")
    case 3:
        return luxString(strings, en: "Man", ru: "Мужчина")
    case 4:
        return luxString(strings, en: "Rough man", ru: "Грубый мужчина")
    case 5:
        return luxString(strings, en: "Demon", ru: "Демон")
    default:
        return luxString(strings, en: "My own voice", ru: "Свой голос")
    }
}

/// What the button of the voices says.
public func luxVoiceButtonLabel(_ voice: Int32, strings: PresentationStrings) -> String {
    let title = luxString(strings, en: "Change my voice", ru: "Подменить голос")
    return voice == 0 ? title : "\(title): \(luxVoiceName(voice, strings: strings))"
}

/// The items of the menu of a message that can be hidden, in the order they have there.
public enum LuxMenuItem: String, CaseIterable {
    case reply
    case copy
    case translate
    case speak
    case save
    case thread
    case edit
    case pin
    case copyLink
    case stickers
    case forward
    case report
    case block
    case history
    case delete
    case select

    /// The same words as in the menu itself. The first one stands for the item in the settings.
    public func titles(_ strings: PresentationStrings) -> [String] {
        switch self {
        case .reply:
            return [strings.Conversation_ContextMenuReply]
        case .copy:
            return [strings.Conversation_ContextMenuCopy]
        case .translate:
            return [strings.Conversation_ContextMenuTranslate]
        case .speak:
            return [strings.Conversation_ContextMenuSpeak]
        case .save:
            return [strings.Gallery_SaveImage, strings.Gallery_SaveVideo, strings.Conversation_SaveToFiles, strings.Conversation_SaveGif]
        case .thread:
            return [strings.Conversation_ContextViewThread]
        case .edit:
            return [strings.Conversation_MessageDialogEdit]
        case .pin:
            return [strings.Conversation_Pin, strings.Conversation_Unpin]
        case .copyLink:
            return [strings.Conversation_ContextMenuCopyLink]
        case .stickers:
            return [strings.StickerPack_ViewPack, strings.Stickers_AddToFavorites, strings.Stickers_RemoveFromFavorites, strings.Stickers_EditSticker]
        case .forward:
            return [strings.Conversation_ContextMenuForward]
        case .report:
            return [strings.Conversation_ContextMenuReport]
        case .block:
            return [strings.Conversation_ContextMenuBlock]
        case .history:
            return [luxString(strings, en: "Edit History", ru: "История изменений")]
        case .delete:
            return [strings.Conversation_ContextMenuDelete]
        case .select:
            return [strings.Conversation_ContextMenuSelect]
        }
    }

    /// The name of the picture the item has in the menu.
    public var iconName: String {
        switch self {
        case .reply:
            return "Chat/Context Menu/Reply"
        case .copy:
            return "Chat/Context Menu/Copy"
        case .translate:
            return "Chat/Context Menu/Translate"
        case .speak:
            return "Chat/Context Menu/Message"
        case .save:
            return "Chat/Context Menu/Save"
        case .thread:
            return "Chat/Context Menu/Replies"
        case .edit:
            return "Chat/Context Menu/Edit"
        case .pin:
            return "Chat/Context Menu/Pin"
        case .copyLink:
            return "Chat/Context Menu/Link"
        case .stickers:
            return "Chat/Context Menu/Sticker"
        case .forward:
            return "Chat/Context Menu/Forward"
        case .report:
            return "Chat/Context Menu/Report"
        case .block:
            return "Chat/Context Menu/Restrict"
        case .history:
            return "Chat/Context Menu/Time"
        case .delete:
            return "Chat/Context Menu/Delete"
        case .select:
            return "Chat/Context Menu/Select"
        }
    }

    public var isDestructive: Bool {
        return self == .delete || self == .block
    }
}
