import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext
import AppBundle

/// The pages of the LuxGram settings.
private enum LuxPage: Equatable {
    case main
    case styles
    case menu
    case mark
    case roundSide
    case roundBitrate
    case voice
}

/// The link to the channel of LuxGram, like "https://t.me/name". There is no such row while it is empty.
private let luxChannelLink: String = ""

private let luxDeletedMarks: [String] = ["🗑", "❌", "👻", "🧹"]
private let luxRoundSides: [Int32] = [320, 400, 480, 560, 640]
/// In kilobits per second, zero leaves the choice to LuxGram.
private let luxRoundBitrates: [Int32] = [0, 1000, 1400, 2000, 3000, 5000, 8000]

private final class LuxArguments {
    let open: (LuxPage) -> Void
    let update: ((LuxSettings) -> LuxSettings) -> Void
    let applyStyle: (Int) -> Void
    let openChannel: () -> Void

    init(open: @escaping (LuxPage) -> Void, update: @escaping ((LuxSettings) -> LuxSettings) -> Void, applyStyle: @escaping (Int) -> Void, openChannel: @escaping () -> Void) {
        self.open = open
        self.update = update
        self.applyStyle = applyStyle
        self.openChannel = openChannel
    }
}

private enum LuxRowKind: Equatable {
    case header(String)
    case note(String)
    case ghost(title: String, value: Bool)
    case toggle(title: String, value: Bool, key: WritableKeyPath<LuxSettings, Bool>)
    case page(title: String, label: String, page: LuxPage)
    case mark(title: String, value: String, checked: Bool)
    case number(title: String, value: Int32, checked: Bool, key: WritableKeyPath<LuxSettings, Int32>)
    case menuItem(LuxMenuItem, visible: Bool)
    case menuAll(title: String)
    case menuPreview(hidden: [String])
    case styles(selected: Int)
    case channel(title: String, label: String)
}

private struct LuxRow: ItemListNodeEntry {
    let stableId: Int32
    let section: ItemListSectionId
    let kind: LuxRowKind

    static func <(lhs: LuxRow, rhs: LuxRow) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! LuxArguments
        switch self.kind {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .note(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .ghost(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.update({ $0.withGhost(value) })
            })
        case let .toggle(title, value, key):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, maximumNumberOfLines: 3, sectionId: self.section, style: .blocks, updated: { value in
                arguments.update({ settings in
                    var settings = settings
                    settings[keyPath: key] = value
                    return settings
                })
            })
        case let .page(title, label, page):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.open(page)
            })
        case let .mark(title, value, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.update({ settings in
                    var settings = settings
                    settings.deletedMark = value
                    return settings
                })
            })
        case let .number(title, value, checked, key):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.update({ settings in
                    var settings = settings
                    settings[keyPath: key] = value
                    return settings
                })
            })
        case let .menuItem(item, visible):
            let theme = presentationData.theme
            let color = item.isDestructive ? theme.list.itemDestructiveColor : theme.list.itemPrimaryTextColor
            let icon = generateTintedImage(image: UIImage(bundleImageName: item.iconName), color: color)
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: icon, title: item.titles(presentationData.strings).first ?? "", value: visible, sectionId: self.section, style: .blocks, updated: { value in
                arguments.update({ settings in
                    var settings = settings
                    settings.hiddenMenuItems.removeAll(where: { $0 == item.rawValue })
                    if !value {
                        settings.hiddenMenuItems.append(item.rawValue)
                    }
                    return settings
                })
            })
        case let .menuAll(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.update({ settings in
                    var settings = settings
                    settings.hiddenMenuItems = []
                    return settings
                })
            })
        case let .menuPreview(hidden):
            return LuxMenuPreviewItem(presentationData: presentationData, hidden: hidden, sectionId: self.section)
        case let .styles(selected):
            return LuxStylesItem(presentationData: presentationData, selected: selected, sectionId: self.section, action: { index in
                arguments.applyStyle(index)
            })
        case let .channel(title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openChannel()
            })
        }
    }
}

/// The rows of a page. A header or a gap starts a new block.
private struct LuxRows {
    let strings: PresentationStrings
    private(set) var rows: [LuxRow] = []
    private var section: ItemListSectionId = 0

    init(strings: PresentationStrings) {
        self.strings = strings
    }

    mutating func add(_ kind: LuxRowKind) {
        self.rows.append(LuxRow(stableId: Int32(self.rows.count), section: self.section, kind: kind))
    }

    mutating func gap() {
        self.section += 1
    }

    mutating func header(en: String, ru: String) {
        self.gap()
        self.add(.header(luxString(self.strings, en: en, ru: ru)))
    }

    mutating func note(en: String, ru: String) {
        self.add(.note(luxString(self.strings, en: en, ru: ru)))
    }

    mutating func toggle(_ settings: LuxSettings, _ key: WritableKeyPath<LuxSettings, Bool>, en: String, ru: String) {
        self.add(.toggle(title: luxString(self.strings, en: en, ru: ru), value: settings[keyPath: key], key: key))
    }

    mutating func page(_ page: LuxPage, label: String, en: String, ru: String) {
        self.add(.page(title: luxString(self.strings, en: en, ru: ru), label: label, page: page))
    }
}

private func luxRoundSideTitle(_ side: Int32) -> String {
    return "\(side)p"
}

private func luxRoundBitrateTitle(_ bitrate: Int32, strings: PresentationStrings) -> String {
    if bitrate == 0 {
        return luxString(strings, en: "Automatic", ru: "Автоматически")
    }
    let whole = bitrate / 1000
    let tenth = bitrate % 1000 / 100
    let separator = luxString(strings, en: ".", ru: ",")
    let value = tenth == 0 ? "\(whole)" : "\(whole)\(separator)\(tenth)"
    return value + luxString(strings, en: " Mbps", ru: " Мбит/с")
}

private func luxMainRows(_ settings: LuxSettings, strings: PresentationStrings) -> [LuxRow] {
    var rows = LuxRows(strings: strings)

    rows.header(en: "Ghost mode", ru: "Режим призрака")
    rows.add(.ghost(title: luxString(strings, en: "Ghost mode", ru: "Режим призрака"), value: settings.isGhost))
    rows.toggle(settings, \.hideRead, en: "Don't send read receipts", ru: "Не отправлять прочтение")
    rows.toggle(settings, \.hideOnline, en: "Don't show me online", ru: "Не показывать, что я в сети")
    rows.toggle(settings, \.hideTyping, en: "Don't show typing and uploads", ru: "Не показывать, что я печатаю")
    rows.toggle(settings, \.hideStories, en: "Don't send story views", ru: "Не отправлять просмотр историй")
    rows.note(
        en: "Instead of “online” people see when you were here last.",
        ru: "Вместо «в сети» люди видят, когда ты был(а) в последний раз."
    )

    rows.header(en: "Messages", ru: "Сообщения")
    rows.toggle(settings, \.keepDeleted, en: "Keep deleted messages", ru: "Сохранять удалённые сообщения")
    rows.toggle(settings, \.keepEdits, en: "Keep edit history", ru: "Сохранять историю изменений")
    rows.page(.mark, label: settings.deletedMark, en: "Mark of a deleted message", ru: "Значок удалённого сообщения")
    rows.toggle(settings, \.allowCopying, en: "Copy and forward from protected chats", ru: "Копировать и пересылать из защищённых чатов")
    let hiddenCount = settings.hiddenMenuItems.count
    rows.page(.menu, label: hiddenCount == 0 ? "" : luxString(strings, en: "\(hiddenCount) hidden", ru: "скрыто \(hiddenCount)"), en: "Message menu", ru: "Меню сообщения")
    rows.note(
        en: "Only messages this device has already received are kept.",
        ru: "Сохраняются только сообщения, которые это устройство уже получило."
    )

    rows.header(en: "Appearance", ru: "Внешний вид")
    let styleIndex = luxStyles.indices.contains(Int(settings.style)) ? Int(settings.style) : 0
    rows.page(.styles, label: luxStyles[styleIndex].title(strings), en: "Style", ru: "Стиль")
    rows.toggle(settings, \.snow, en: "Falling snow in the “Snowfall” style", ru: "Падающий снег в стиле «Снежок»")
    rows.toggle(settings, \.folderTags, en: "Folder tags in the chat list", ru: "Теги папок в списке чатов")
    rows.toggle(settings, \.hidePhone, en: "Hide my phone number", ru: "Скрыть мой номер телефона")
    rows.note(
        en: "The number is hidden only on this device. Who can see it in Telegram is set in Privacy.",
        ru: "Номер скрывается только на экране этого устройства. Кому он виден в самом Telegram, выбирается в разделе «Конфиденциальность»."
    )

    rows.header(en: "Video messages", ru: "Кружочки и квадраты")
    rows.toggle(settings, \.roundSquare, en: "Square instead of a circle", ru: "Квадрат вместо кружка")
    rows.toggle(settings, \.roundInfo, en: "Quality and size while recording", ru: "Качество и вес во время записи")
    rows.toggle(settings, \.roundExposure, en: "Exposure slider while recording", ru: "Ползунок выдержки во время записи")
    rows.page(.roundSide, label: luxRoundSideTitle(settings.roundSide), en: "Resolution", ru: "Разрешение")
    rows.page(.roundBitrate, label: luxRoundBitrateTitle(settings.roundBitrate, strings: strings), en: "Bitrate", ru: "Битрейт")
    rows.note(
        en: "Telegram takes circles up to 640p and 12 MB. A square goes as an ordinary video and has no such limit.",
        ru: "Telegram принимает кружки до 640p и 12 МБ. Квадрат уходит обычным видео, у него такого предела нет."
    )

    rows.header(en: "Voice changer", ru: "Подмена голоса")
    rows.page(.voice, label: luxVoiceName(settings.voice, strings: strings), en: "Voice in voice and video messages", ru: "Голос в голосовых и кружках")
    rows.note(
        en: "An artificial voice says your words, your own one isn't in the message at all, so no program can bring it back. The words, the accent and the manner of speaking stay: who knows you well may guess by them. The voice can also be chosen while recording, with the mask over the microphone.",
        ru: "Твои слова произносит искусственный голос, твоего в сообщении нет совсем, поэтому никакая программа его не вернёт. Слова, акцент и манера говорить остаются: по ним близкий человек может догадаться. Голос можно сменить и во время записи, кнопкой с маской над микрофоном."
    )

    rows.header(en: "Files and calls", ru: "Файлы и звонки")
    rows.toggle(settings, \.cleanFiles, en: "Remove the date and place of shooting", ru: "Убирать дату и место съёмки")
    rows.toggle(settings, \.askBeforeCall, en: "Ask before a call", ru: "Спрашивать перед звонком")
    rows.note(
        en: "Photos and videos sent as files keep where, when and with what they were taken. LuxGram takes this out before sending, the picture itself stays the same.",
        ru: "В фото и видео, отправленных файлом, записано, где, когда и чем они сняты. LuxGram убирает это перед отправкой, сама картинка не меняется."
    )

    if !luxChannelLink.isEmpty {
        rows.gap()
        rows.add(.channel(title: luxString(strings, en: "LuxGram channel", ru: "Канал LuxGram"), label: luxString(strings, en: "News", ru: "Новости")))
    }
    return rows.rows
}

private func luxPageRows(_ page: LuxPage, settings: LuxSettings, strings: PresentationStrings) -> [LuxRow] {
    var rows = LuxRows(strings: strings)
    switch page {
    case .main:
        return luxMainRows(settings, strings: strings)
    case .styles:
        rows.gap()
        rows.add(.styles(selected: Int(settings.style)))
        rows.note(
            en: "A style changes the colors, the bubbles and the picture in the chats. After it everything can still be changed in Appearance.",
            ru: "Стиль меняет цвета, сообщения и картинку в чатах. После него всё можно поправить в разделе «Оформление»."
        )
    case .menu:
        rows.header(en: "Preview", ru: "Предпросмотр")
        rows.add(.menuPreview(hidden: settings.hiddenMenuItems))
        rows.header(en: "Items of the menu", ru: "Выбрать пункты меню")
        for item in LuxMenuItem.allCases {
            rows.add(.menuItem(item, visible: !settings.hiddenMenuItems.contains(item.rawValue)))
        }
        if settings.hiddenMenuItems.count >= LuxMenuItem.allCases.count {
            rows.note(en: "No items are left, the menu will not open.", ru: "Пунктов не осталось, меню не откроется.")
        } else {
            rows.note(en: "Telegram shows an item only where it makes sense.", ru: "Telegram показывает пункт только там, где он имеет смысл.")
        }
        if !settings.hiddenMenuItems.isEmpty {
            rows.gap()
            rows.add(.menuAll(title: luxString(strings, en: "Show all items", ru: "Показать все пункты")))
        }
    case .mark:
        rows.header(en: "Before the time of the message", ru: "Перед временем сообщения")
        let word = luxString(strings, en: "deleted", ru: "удалено")
        for mark in luxDeletedMarks + [word] {
            rows.add(.mark(title: mark, value: mark, checked: settings.deletedMark == mark))
        }
    case .roundSide:
        rows.header(en: "Resolution", ru: "Разрешение")
        for side in luxRoundSides {
            rows.add(.number(title: luxRoundSideTitle(side), value: side, checked: settings.roundSide == side, key: \.roundSide))
        }
    case .roundBitrate:
        rows.header(en: "Bitrate", ru: "Битрейт")
        for bitrate in luxRoundBitrates {
            rows.add(.number(title: luxRoundBitrateTitle(bitrate, strings: strings), value: bitrate, checked: settings.roundBitrate == bitrate, key: \.roundBitrate))
        }
        rows.note(
            en: "For circles LuxGram uses not more than 1.4 Mbps, so that a minute fits into 12 MB.",
            ru: "Для кружков LuxGram берёт не больше 1,4 Мбит/с, чтобы минута записи уместилась в 12 МБ."
        )
    case .voice:
        rows.header(en: "Voice", ru: "Голос")
        for voice in luxVoices {
            rows.add(.number(title: luxVoiceName(voice, strings: strings), value: voice, checked: settings.voice == voice, key: \.voice))
        }
    }
    return rows.rows
}

private func luxPageTitle(_ page: LuxPage, strings: PresentationStrings) -> String {
    switch page {
    case .main:
        return luxString(strings, en: "LuxGram settings", ru: "Настройки LuxGram")
    case .styles:
        return luxString(strings, en: "Style", ru: "Стиль")
    case .menu:
        return luxString(strings, en: "Message menu", ru: "Меню сообщения")
    case .mark:
        return luxString(strings, en: "Mark of a deleted message", ru: "Значок удалённого")
    case .roundSide:
        return luxString(strings, en: "Resolution", ru: "Разрешение")
    case .roundBitrate:
        return luxString(strings, en: "Bitrate", ru: "Битрейт")
    case .voice:
        return luxString(strings, en: "Voice", ru: "Голос")
    }
}

/// The settings of LuxGram, opened from Telegram's own ones.
public func luxSettingsController(context: AccountContext) -> ViewController {
    return luxPageController(context: context, page: .main)
}

private func luxPageController(context: AccountContext, page: LuxPage) -> ViewController {
    var pushControllerImpl: ((ViewController) -> Void)?
    var openChannelImpl: (() -> Void)?

    let arguments = LuxArguments(open: { page in
        pushControllerImpl?(luxPageController(context: context, page: page))
    }, update: { f in
        LuxSettingsStore.shared.update(f)
    }, applyStyle: { index in
        luxApplyStyle(context: context, index: index)
    }, openChannel: {
        openChannelImpl?()
    })

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        LuxSettingsStore.shared.signal
    )
    |> deliverOnMainQueue
    |> map { presentationData, settings -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let presentationData = presentationData.withUpdated(theme: presentationData.theme.withModalBlocksBackground())
        let strings = presentationData.strings
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(luxPageTitle(page, strings: strings)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: luxPageRows(page, settings: settings, strings: strings), style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    pushControllerImpl = { [weak controller] c in
        controller?.push(c)
    }
    openChannelImpl = { [weak controller] in
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: luxChannelLink, forceExternal: false, presentationData: context.sharedContext.currentPresentationData.with { $0 }, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    return controller
}
