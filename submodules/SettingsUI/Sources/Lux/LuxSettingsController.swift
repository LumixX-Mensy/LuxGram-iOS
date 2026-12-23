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
import PromptUI

/// The pages of the LuxGram settings.
private enum LuxPage: Equatable {
    case main
    case styles
    case menu
    case mark
    case roundSide
    case roundBitrate
    case animatedThemes
    case tabBar
}

/// The link to the channel of LuxGram, like "https://t.me/name". There is no such row while it is empty.
private let luxChannelLink: String = ""

private let luxDeletedMarks: [String] = ["🗑", "❌", "👻", "🧹"]

struct LuxAnimatedTheme {
    let id: Int32
    let en: String
    let ru: String
}

private let luxAnimatedThemes: [LuxAnimatedTheme] = [
    LuxAnimatedTheme(id: 0, en: "None", ru: "Нет"),
    LuxAnimatedTheme(id: 1, en: "Aurora Borealis", ru: "Северное сияние"),
    LuxAnimatedTheme(id: 2, en: "Neon Pulse", ru: "Неоновый пульс"),
    LuxAnimatedTheme(id: 3, en: "Ocean Wave", ru: "Океанская волна"),
    LuxAnimatedTheme(id: 4, en: "Fireflies", ru: "Светлячки"),
    LuxAnimatedTheme(id: 5, en: "Stardust", ru: "Звёздная пыль"),
    LuxAnimatedTheme(id: 6, en: "Cherry Blossom", ru: "Сакура"),
    LuxAnimatedTheme(id: 7, en: "Cyber Grid", ru: "Кибер-сетка"),
]
private let luxRoundSides: [Int32] = [320, 400, 480, 560, 640]
/// In kilobits per second, zero leaves the choice to LuxGram.
private let luxRoundBitrates: [Int32] = [0, 1000, 1400, 2000, 3000, 5000, 8000]

private final class LuxArguments {
    let open: (LuxPage) -> Void
    let update: ((LuxSettings) -> LuxSettings) -> Void
    let applyStyle: (Int) -> Void
    let openChannel: () -> Void
    let editText: (String, String, String) -> Void

    init(open: @escaping (LuxPage) -> Void, update: @escaping ((LuxSettings) -> LuxSettings) -> Void, applyStyle: @escaping (Int) -> Void, openChannel: @escaping () -> Void, editText: @escaping (String, String, String) -> Void) {
        self.open = open
        self.update = update
        self.applyStyle = applyStyle
        self.openChannel = openChannel
        self.editText = editText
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
    case info(title: String, value: String)
    case animatedTheme(title: String, value: Int32, checked: Bool)
    case channel(title: String, label: String)
    case tab(id: String, title: String, visible: Bool)
    case editable(title: String, value: String, placeholder: String, key: String)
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
        case let .info(title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, labelStyle: .detailText, sectionId: self.section, style: .blocks, action: {})
        case let .animatedTheme(title, value, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.update({ settings in
                    var settings = settings
                    settings.animatedTheme = value
                    return settings
                })
            })
        case let .channel(title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openChannel()
            })
        case let .tab(id, title, visible):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: visible, sectionId: self.section, style: .blocks, updated: { value in
                arguments.update({ settings in
                    var settings = settings
                    if value {
                        settings.hiddenTabs.removeAll(where: { $0 == id })
                    } else {
                        if !settings.hiddenTabs.contains(id) {
                            settings.hiddenTabs.append(id)
                        }
                    }
                    return settings
                })
            })
        case let .editable(title, value, placeholder, key):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value.isEmpty ? placeholder : value, labelStyle: .detailText, sectionId: self.section, style: .blocks, action: {
                arguments.editText(title, value, key)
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

    rows.header(en: “Tab bar”, ru: “Нижнее меню”)
    let visibleCount = settings.tabOrder.count - settings.hiddenTabs.count
    rows.page(.tabBar, label: luxString(strings, en: “\(visibleCount) tabs”, ru: “\(visibleCount) вкл.”), en: “Tabs”, ru: “Вкладки”)
    rows.note(
        en: “Show, hide or reorder tabs at the bottom of the screen.”,
        ru: “Показать, скрыть или поменять местами вкладки внизу экрана.”
    )

    rows.header(en: “Appearance”, ru: “Внешний вид”)
    let styleIndex = luxStyles.indices.contains(Int(settings.style)) ? Int(settings.style) : 0
    rows.page(.styles, label: luxStyles[styleIndex].title(strings), en: “Style”, ru: “Стиль”)
    let animThemeIndex = luxAnimatedThemes.first(where: { $0.id == settings.animatedTheme }) ?? luxAnimatedThemes[0]
    rows.page(.animatedThemes, label: luxString(strings, en: animThemeIndex.en, ru: animThemeIndex.ru), en: “Animation theme”, ru: “Тема анимации”)
    rows.toggle(settings, \.snow, en: “Falling snow in the “Snowfall” style”, ru: “Падающий снег в стиле «Снежок»”)
    rows.toggle(settings, \.disableLiquidGlass, en: “Disable Liquid Glass”, ru: “Отключить Liquid Glass”)
    rows.toggle(settings, \.folderTags, en: “Folder tags in the chat list”, ru: “Теги папок в списке чатов”)
    rows.toggle(settings, \.hidePhone, en: “Hide my phone number”, ru: “Скрыть мой номер телефона”)
    rows.note(
        en: “Liquid Glass is the translucent effect of iOS 26. Turning it off switches to the classic flat look.”,
        ru: “Liquid Glass — полупрозрачный эффект iOS 26. При отключении используется классический плоский вид.”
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

    rows.header(en: "Files and calls", ru: "Файлы и звонки")
    rows.toggle(settings, \.cleanFiles, en: "Remove the date and place of shooting", ru: "Убирать дату и место съёмки")
    rows.toggle(settings, \.askBeforeCall, en: "Ask before a call", ru: "Спрашивать перед звонком")
    rows.note(
        en: "Photos and videos sent as files keep where, when and with what they were taken. LuxGram takes this out before sending, the picture itself stays the same.",
        ru: "В фото и видео, отправленных файлом, записано, где, когда и чем они сняты. LuxGram убирает это перед отправкой, сама картинка не меняется."
    )

    rows.header(en: "Privacy & Security", ru: "Приватность и безопасность")
    rows.toggle(settings, \.bypassViewOnce, en: "Bypass view-once", ru: "Обход одноразовых сообщений")
    rows.toggle(settings, \.localPremium, en: "Local Premium", ru: "Локальный Premium")
    rows.toggle(settings, \.bypassFolderLimit, en: "Bypass folder limit", ru: "Обход лимита папок")
    rows.toggle(settings, \.sendPhotosLossless, en: "Send photos lossless", ru: "Отправлять фото без сжатия")
    rows.note(
        en: "View-once messages stay on screen. Local Premium activates premium features locally. Lossless sends photos as documents.",
        ru: "Одноразовые сообщения остаются на экране. Локальный Premium активирует премиум-функции. Без сжатия — фото отправляются документом."
    )

    rows.header(en: "Editing", ru: "Редактирование")
    rows.toggle(settings, \.doubleTapEdit, en: "Double-tap to edit", ru: "Двойное нажатие для редактирования")
    rows.note(
        en: "Double-tap your own message to start editing it right away.",
        ru: "Двойное нажатие на своё сообщение сразу открывает редактирование."
    )

    rows.header(en: "Device", ru: "Устройство")
    rows.add(.editable(
        title: luxString(strings, en: "Device model", ru: "Модель устройства"),
        value: settings.spoofDevice,
        placeholder: luxString(strings, en: "Default", ru: "По умолчанию"),
        key: "spoofDevice"
    ))
    rows.add(.editable(
        title: luxString(strings, en: "System version", ru: "Версия ОС"),
        value: settings.spoofSystemVersion,
        placeholder: luxString(strings, en: "Default", ru: "По умолчанию"),
        key: "spoofSystemVersion"
    ))
    rows.note(
        en: "Changes the device model and OS version that Telegram's servers see. Restart the app after changing.",
        ru: "Меняет модель устройства и версию ОС, которые видят серверы Telegram. После изменения перезапустите приложение."
    )

    rows.header(en: "Location", ru: "Местоположение")
    rows.toggle(settings, \.spoofLocationEnabled, en: "Spoof location", ru: "Подмена местоположения")
    rows.add(.editable(
        title: luxString(strings, en: "Latitude", ru: "Широта"),
        value: settings.spoofLatitude == 0 ? "" : String(format: "%.6f", settings.spoofLatitude),
        placeholder: "0.000000",
        key: "spoofLatitude"
    ))
    rows.add(.editable(
        title: luxString(strings, en: "Longitude", ru: "Долгота"),
        value: settings.spoofLongitude == 0 ? "" : String(format: "%.6f", settings.spoofLongitude),
        placeholder: "0.000000",
        key: "spoofLongitude"
    ))
    rows.note(
        en: "When enabled, all location features use the specified coordinates instead of the real ones.",
        ru: "При включении все функции местоположения используют указанные координаты вместо реальных."
    )

    rows.header(en: "Voice", ru: "Голос")
    rows.add(.editable(
        title: luxString(strings, en: "Voice pitch", ru: "Высота голоса"),
        value: settings.voicePitchShift == 1.0 ? "" : String(format: "%.1f", settings.voicePitchShift),
        placeholder: "1.0",
        key: "voicePitchShift"
    ))
    rows.note(
        en: "Changes the pitch of voice messages before sending. 1.0 — normal, below 1.0 — lower, above — higher.",
        ru: "Изменяет высоту голоса в голосовых сообщениях перед отправкой. 1.0 — обычная, ниже 1.0 — ниже, выше — выше."
    )

    rows.header(en: "Translation", ru: "Перевод")
    rows.toggle(settings, \.translationEnabled, en: "Enable translation", ru: "Включить перевод")
    rows.add(.editable(
        title: luxString(strings, en: "Target language", ru: "Целевой язык"),
        value: settings.translationLanguage,
        placeholder: luxString(strings, en: "Auto", ru: "Авто"),
        key: "translationLanguage"
    ))
    rows.note(
        en: "Adds a translate button to the message menu.",
        ru: "Добавляет кнопку перевода в меню сообщения."
    )

    rows.header(en: "Fonts", ru: "Шрифты")
    rows.add(.editable(
        title: luxString(strings, en: "Custom font", ru: "Кастомный шрифт"),
        value: settings.customFontName,
        placeholder: luxString(strings, en: "System font", ru: "Системный шрифт"),
        key: "customFontName"
    ))
    rows.note(
        en: "Enter a font family name installed on the device. Leave empty for the system font. Restart the app after changing.",
        ru: "Введите название семейства шрифта, установленного на устройстве. Оставьте пустым для системного шрифта. Перезапустите приложение после изменения."
    )

    rows.header(en: "Network", ru: "Сеть")
    rows.toggle(settings, \.dnsOverHttps, en: "DNS-over-HTTPS", ru: "DNS-over-HTTPS")
    rows.add(.editable(
        title: luxString(strings, en: "DNS server", ru: "DNS-сервер"),
        value: settings.customDnsServer,
        placeholder: "https://1.1.1.1/dns-query",
        key: "customDnsServer"
    ))
    rows.note(
        en: "Uses encrypted DNS requests. Default server is Cloudflare (1.1.1.1).",
        ru: "Использует зашифрованные DNS-запросы. Сервер по умолчанию — Cloudflare (1.1.1.1)."
    )

    rows.header(en: "Media", ru: "Медиа")
    rows.toggle(settings, \.pipEnabled, en: "Picture-in-Picture", ru: "Картинка в картинке")
    rows.toggle(settings, \.roundFromGallery, en: "Round videos from gallery", ru: "Кружки из галереи")
    rows.note(
        en: "PiP lets you watch videos in a floating window. Round from gallery lets you pick a video and send it as a circle.",
        ru: "PiP позволяет смотреть видео в плавающем окне. Кружки из галереи позволяют выбрать видео и отправить его кружком."
    )

    rows.header(en: "Account", ru: "Аккаунт")
    rows.add(.info(title: luxString(strings, en: "Last login", ru: "Последний вход"), value: settings.lastLoginFormatted))
    rows.note(
        en: "The exact time of the last app launch on this device, down to the millisecond.",
        ru: "Точное время последнего запуска приложения на этом устройстве, до миллисекунды."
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
    case .animatedThemes:
        rows.header(en: "Animation theme", ru: "Тема анимации")
        for theme in luxAnimatedThemes {
            rows.add(.animatedTheme(title: luxString(strings, en: theme.en, ru: theme.ru), value: theme.id, checked: settings.animatedTheme == theme.id))
        }
        rows.note(
            en: "An animation theme adds moving effects to the chat background and transitions between screens.",
            ru: "Тема анимации добавляет движущиеся эффекты на фон чатов и переходы между экранами."
        )
    case .tabBar:
        let tabNames: [String: (en: String, ru: String)] = [
            "contacts": (en: "Contacts", ru: "Контакты"),
            "calls": (en: "Calls", ru: "Звонки"),
            "chats": (en: "Chats", ru: "Чаты"),
            "settings": (en: "Settings", ru: "Настройки"),
        ]
        rows.header(en: "Tabs", ru: "Вкладки")
        for tabId in settings.tabOrder {
            let names = tabNames[tabId] ?? (en: tabId, ru: tabId)
            let visible = !settings.hiddenTabs.contains(tabId)
            rows.add(.tab(id: tabId, title: luxString(strings, en: names.en, ru: names.ru), visible: visible))
        }
        rows.note(
            en: "Toggle tabs on and off. The order follows the list above. Chats cannot be fully hidden — it stays as a fallback.",
            ru: "Включайте и выключайте вкладки. Порядок следует за списком выше. Чаты нельзя полностью скрыть — они остаются как запасной вариант."
        )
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
    case .animatedThemes:
        return luxString(strings, en: "Animation theme", ru: "Тема анимации")
    case .tabBar:
        return luxString(strings, en: "Tab bar", ru: "Нижнее меню")
    }
}

/// The settings of LuxGram, opened from Telegram's own ones.
public func luxSettingsController(context: AccountContext) -> ViewController {
    return luxPageController(context: context, page: .main)
}

private func luxPageController(context: AccountContext, page: LuxPage) -> ViewController {
    var pushControllerImpl: ((ViewController) -> Void)?
    var openChannelImpl: (() -> Void)?
    var presentImpl: ((ViewController) -> Void)?

    let arguments = LuxArguments(open: { page in
        pushControllerImpl?(luxPageController(context: context, page: page))
    }, update: { f in
        LuxSettingsStore.shared.update(f)
    }, applyStyle: { index in
        luxApplyStyle(context: context, index: index)
    }, openChannel: {
        openChannelImpl?()
    }, editText: { title, currentValue, key in
        let controller = promptController(context: context, text: title, value: currentValue, placeholder: "", apply: { value in
            guard let value = value else { return }
            LuxSettingsStore.shared.update { s in
                var s = s
                switch key {
                case "spoofDevice": s.spoofDevice = value
                case "spoofSystemVersion": s.spoofSystemVersion = value
                case "spoofLatitude": s.spoofLatitude = Double(value) ?? 0
                case "spoofLongitude": s.spoofLongitude = Double(value) ?? 0
                case "voicePitchShift": s.voicePitchShift = max(0.5, min(2.0, Float(value) ?? 1.0))
                case "translationLanguage": s.translationLanguage = value
                case "customFontName":
                    s.customFontName = value
                    Font.customFontName = value
                case "customDnsServer": s.customDnsServer = value
                default: break
                }
                return s
            }
        })
        presentImpl?(controller)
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
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    return controller
}
