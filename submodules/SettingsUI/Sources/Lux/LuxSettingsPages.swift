import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData

/// The link to the channel of LuxGram, like "https://t.me/name". There is no such row while it is empty.
let luxChannelLink: String = ""
/// Where new versions of LuxGram for the iPhone are.
let luxUpdatesLink: String = "https://github.com/LumixX-Mensy/LuxGram-iOS/releases/latest"

/// What the pages show besides the settings of LuxGram.
struct LuxPageState: Equatable {
    var settings: LuxSettings
    /// Telegram keeps these two itself.
    var hidesArchive: Bool
    var highQualityPhotos: Bool
    /// The words of the filters as they are being typed.
    var words: String
    var tabsOffer: LuxTabsOffer
    /// This account shows the sign of LuxGram to others.
    var badge: Bool
}

private let luxRoundSides: [Int32] = [320, 480, 640, 720, 1080, 2160]
/// In kilobits per second, zero leaves the choice to LuxGram.
private let luxRoundBitrates: [Int32] = [0, 50000, 30000, 20000, 12000, 8000, 4000, 2000, 1200, 750]
private let luxSeekSteps: [Int32] = [5, 10, 15, 30, 60]

func luxVersion() -> String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? ""
    let build = info?["CFBundleVersion"] as? String ?? ""
    return build.isEmpty ? version : "\(version) (\(build))"
}

private func luxRoundSideTitle(_ side: Int32) -> String {
    return side == 2160 ? "4K" : "\(side)p"
}

private func luxRoundBitrateTitle(_ bitrate: Int32, strings: PresentationStrings) -> String {
    if bitrate == 0 {
        return luxString(strings, en: "Automatic", ru: "Автоматически")
    }
    let value = String(format: "%g", Double(bitrate) / 1000.0)
    let separator = luxString(strings, en: ".", ru: ",")
    return value.replacingOccurrences(of: ".", with: separator) + luxString(strings, en: " Mbps", ru: " Мбит/с")
}

private func luxMarkTitle(_ mark: String, strings: PresentationStrings) -> String {
    switch mark {
    case "":
        return luxString(strings, en: "No mark", ru: "Без метки")
    case "🗑":
        return luxString(strings, en: "🗑  Trash bin", ru: "🗑  Корзина")
    case "✕":
        return luxString(strings, en: "✕  Cross", ru: "✕  Крестик")
    case "👻":
        return luxString(strings, en: "👻  Ghost", ru: "👻  Призрак")
    case "🧹":
        return luxString(strings, en: "🧹  Broom", ru: "🧹  Метла")
    default:
        return luxString(strings, en: "The word “\(mark)”", ru: "Слово «\(mark)»")
    }
}

private func luxMarkColorTitle(_ color: Int32, strings: PresentationStrings) -> String {
    switch color {
    case 1:
        return luxString(strings, en: "Red", ru: "Красный")
    case 2:
        return luxString(strings, en: "Orange", ru: "Оранжевый")
    case 3:
        return luxString(strings, en: "Pink", ru: "Розовый")
    case 4:
        return luxString(strings, en: "Purple", ru: "Фиолетовый")
    case 5:
        return luxString(strings, en: "Blue", ru: "Синий")
    case 6:
        return luxString(strings, en: "Dark red", ru: "Тёмно-красный")
    case 7:
        return luxString(strings, en: "Indigo", ru: "Индиго")
    default:
        return luxString(strings, en: "Like the time", ru: "Как у времени")
    }
}

private func luxStyleTitle(_ settings: LuxSettings, strings: PresentationStrings) -> String {
    let index = luxStyles.indices.contains(Int(settings.style)) ? Int(settings.style) : 0
    return luxStyles[index].title(strings)
}

func luxPageTitle(_ page: LuxPage, strings: PresentationStrings) -> String {
    switch page {
    case .main:
        return luxString(strings, en: "LuxGram settings", ru: "Настройки LuxGram")
    case .ghost:
        return luxString(strings, en: "Ghost mode", ru: "Режим призрака")
    case .spy:
        return luxString(strings, en: "Spy", ru: "Шпион")
    case .mark:
        return luxString(strings, en: "Mark of deleted messages", ru: "Метка удалённых")
    case .markColor:
        return luxString(strings, en: "Color of the mark", ru: "Цвет метки")
    case .filters:
        return luxString(strings, en: "Filters", ru: "Фильтры")
    case .filterWords:
        return luxString(strings, en: "Filter list", ru: "Список фильтров")
    case .general:
        return luxString(strings, en: "General", ru: "Основные")
    case .look:
        return luxString(strings, en: "Appearance", ru: "Внешний вид")
    case .styles:
        return luxString(strings, en: "Style", ru: "Стиль")
    case .tabs:
        return luxString(strings, en: "Bottom tabs", ru: "Нижние вкладки")
    case .chats:
        return luxString(strings, en: "Chats", ru: "Чаты")
    case .menu:
        return luxString(strings, en: "Message menu", ru: "Меню сообщения")
    case .media:
        return luxString(strings, en: "Photos and videos", ru: "Фото и видео")
    case .voice:
        return luxString(strings, en: "Change my voice", ru: "Подменить голос")
    case .round:
        return luxString(strings, en: "Video messages", ru: "Кружочки и квадраты")
    case .roundBitrate:
        return luxString(strings, en: "Bitrate", ru: "Битрейт")
    case .motion:
        return luxString(strings, en: "Moving background", ru: "Анимированный фон")
    case .font:
        return luxString(strings, en: "Font", ru: "Шрифт")
    case .traces:
        return luxString(strings, en: "What others see", ru: "Что видят другие")
    case .other:
        return luxString(strings, en: "Other", ru: "Другое")
    }
}

func luxPageRows(_ page: LuxPage, state: LuxPageState, strings: PresentationStrings) -> [LuxRow] {
    var rows = LuxRows(strings: strings)
    let settings = state.settings
    switch page {
    case .main:
        luxFillMain(&rows, settings)
    case .ghost:
        luxFillGhost(&rows, settings)
    case .spy:
        luxFillSpy(&rows, settings)
    case .mark:
        luxFillMark(&rows, settings)
    case .markColor:
        luxFillMarkColor(&rows, settings)
    case .filters:
        luxFillFilters(&rows, settings)
    case .filterWords:
        luxFillFilterWords(&rows, state)
    case .general:
        luxFillGeneral(&rows, state)
    case .look:
        luxFillLook(&rows, settings)
    case .styles:
        luxFillStyles(&rows, settings)
    case .tabs:
        luxFillTabs(&rows, state)
    case .chats:
        luxFillChats(&rows, settings)
    case .menu:
        luxFillMenu(&rows, settings)
    case .media:
        luxFillMedia(&rows, state)
    case .voice:
        luxFillVoice(&rows, settings)
    case .round:
        luxFillRound(&rows, settings)
    case .roundBitrate:
        luxFillRoundBitrate(&rows, settings)
    case .motion:
        luxFillMotion(&rows, state.settings)
    case .font:
        luxFillFont(&rows, state.settings)
    case .traces:
        luxFillTraces(&rows, state.settings)
    case .other:
        luxFillOther(&rows)
    }
    return rows.rows
}

/// The cards at the top of the main page, their order is the one of `LuxAction.card`.
private func luxCards(_ settings: LuxSettings, strings: PresentationStrings) -> [LuxStatusCard] {
    return [
        LuxStatusCard(
            icon: LuxIcon(name: "Ghost", color: 0x8E5CF7),
            title: luxString(strings, en: "Ghost", ru: "Призрак"),
            state: settings.isGhost ? luxString(strings, en: "on", ru: "включён") : luxString(strings, en: "off", ru: "выключен"),
            isOn: settings.isGhost
        ),
        LuxStatusCard(
            icon: LuxIcon(name: "Messages", color: 0xF2453D),
            title: luxString(strings, en: "Deleted", ru: "Удалённые"),
            state: settings.keepDeleted ? luxString(strings, en: "stay", ru: "остаются") : luxString(strings, en: "disappear", ru: "исчезают"),
            isOn: settings.keepDeleted
        ),
        LuxStatusCard(
            icon: LuxIcon(name: "Location", color: 0x2BB673),
            title: luxString(strings, en: "Date and place", ru: "Дата и место"),
            state: settings.cleanFiles ? luxString(strings, en: "are removed", ru: "удаляются") : luxString(strings, en: "are sent", ru: "отправляются"),
            isOn: settings.cleanFiles
        )
    ]
}

private func luxFillMain(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.gap()
    rows.add(.status(version: rows.text("version ", "версия ") + luxVersion(), cards: luxCards(settings, strings: rows.strings)))

    rows.gap()
    rows.page(.ghost, icon: LuxIcon(name: "Ghost", color: 0x8E5CF7), "Ghost mode", "Режим призрака",
        infoEn: "Read, be online, type and watch stories unnoticed",
        infoRu: "Читать, быть в сети, печатать и смотреть истории незаметно")
    rows.page(.spy, icon: LuxIcon(name: "Privacy", color: 0xF2453D), "Spy", "Шпион",
        infoEn: "Deleted and edited messages stay with you",
        infoRu: "Удалённые и изменённые сообщения остаются у тебя")
    rows.page(.filters, icon: LuxIcon(name: "NoAds", color: 0x2BB673), "Filters", "Фильтры",
        infoEn: "No ads and no messages with words you don't want",
        infoRu: "Без рекламы и сообщений с ненужными словами")

    rows.gap()
    rows.page(.general, icon: LuxIcon(name: "Settings", color: 0x3D8BFD), "General", "Основные",
        infoEn: "Profile, numbers and time, archive, calls",
        infoRu: "Профиль, числа и время, архив, звонки")
    rows.page(.look, icon: LuxIcon(name: "Appearance", color: 0xFF9500), "Appearance", "Внешний вид",
        infoEn: "Style, shape of avatars, main screen, folders, bubbles",
        infoRu: "Стиль, форма аватарок, главный экран, папки, пузыри")
    rows.page(.chats, icon: LuxIcon(name: "Chat", color: 0x18AFC4), "Chats", "Чаты",
        infoEn: "Stickers, reactions, gestures, typing, message menu",
        infoRu: "Стикеры, реакции, жесты, ввод, меню сообщения")

    rows.gap()
    rows.page(.round, icon: LuxIcon(name: "Video", color: 0xFF5B2E), "Video messages", "Кружочки и квадраты",
        infoEn: "Shape, quality up to 4K, 60 frames, bitrate, stabilization",
        infoRu: "Форма, качество до 4K, 60 кадров, битрейт, стабилизация")
    rows.page(.voice, icon: LuxIcon(name: "Microphone", color: 0xE0457B), "Change my voice", "Подменить голос",
        infoEn: "Child, girl, man, rough man, demon",
        infoRu: "Ребёнок, девушка, мужчина, грубый мужчина, демон")
    rows.page(.media, icon: LuxIcon(name: "Photo", color: 0x2F6FED), "Photos and videos", "Фото и видео",
        infoEn: "Sending without compression, no date and place, rewinding",
        infoRu: "Отправка без сжатия, без даты и места, перемотка")
    rows.page(.other, icon: LuxIcon(name: "Data", color: 0x8E8E93), "Other", "Другое",
        infoEn: "New versions, moving and resetting the settings",
        infoRu: "Обновления, перенос и сброс настроек")

    rows.gap()
    rows.add(.button(title: rows.text("LuxGram channel", "Канал LuxGram"), text: rows.text("News and new versions", "Новости и новые версии"), action: .channel), shown: !luxChannelLink.isEmpty)
}

private func luxFillGhost(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.gap()
    rows.add(.ghost(title: rows.text("Ghost mode", "Режим призрака"), text: rows.text("Everything below at once. The same switch is on the main page of these settings.", "Всё, что ниже, одним нажатием. Такой же переключатель есть на главной странице этих настроек."), value: settings.isGhost))

    rows.header("What to hide", "Что скрывать")
    rows.toggle(settings, \.hideRead, "Don't send read receipts", "Не отправлять прочтение",
        infoEn: "You read a message, and the other person still sees one tick.",
        infoRu: "Ты прочитал(а) сообщение, а у собеседника по-прежнему одна галочка.")
    rows.toggle(settings, \.hideOnline, "Don't show me online", "Не показывать, что я в сети",
        infoEn: "Instead of “online” people see when you were last seen.",
        infoRu: "Вместо «в сети» люди видят, когда ты был(а) в последний раз.")
    rows.toggle(settings, \.hideTyping, "Don't show typing and uploads", "Не показывать, что я печатаю",
        infoEn: "Neither “typing…” nor “sending a photo” nor “recording a voice message” is shown.",
        infoRu: "Не будет ни «печатает…», ни «отправляет фото», ни «записывает голосовое».")
    rows.toggle(settings, \.hideStories, "Don't send story views", "Не отправлять просмотр историй",
        infoEn: "The author won't find you among the viewers of a story.",
        infoRu: "Автор не увидит тебя в списке посмотревших историю.")
    rows.toggle(settings, \.storiesAsk, "Ask before opening stories", "Спрашивать перед чужими историями",
        infoEn: "Before a story opens, the app asks whether to watch it unnoticed or as usual.",
        infoRu: "Когда откроешь историю, появится вопрос: посмотреть незаметно или как обычно.")

    rows.header("When I act", "Когда я что-то делаю")
    rows.toggle(settings, \.readAfterSend, "Read the chat when I reply", "Отмечать прочитанным после ответа",
        infoEn: "An answer shows anyway that you have seen the chat, so it becomes read.",
        infoRu: "Ответ и так выдаёт, что ты видел(а) переписку, поэтому чат станет прочитанным.")

    rows.header("Send without sound", "Отправлять сообщения без звука")
    let titles = [rows.text("Never", "Никогда"), rows.text("In ghost mode", "В режиме призрака"), rows.text("Always", "Всегда")]
    for (index, title) in titles.enumerated() {
        rows.number(settings, \.silent, Int32(index), title: title)
    }
    rows.note("People get a notification without a sound.", "Людям придёт уведомление без звука.")
}

private func luxFillSpy(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("What to keep", "Что сохранять")
    rows.toggle(settings, \.keepDeleted, "Keep deleted messages", "Сохранять удалённые сообщения",
        infoEn: "Somebody deletes a message, and it stays in your chat, even after the app is closed.",
        infoRu: "Кто-то удалит сообщение, а у тебя в чате оно останется, даже если закрыть приложение.")
    rows.toggle(settings, \.keepEdits, "Keep edit history", "Сохранять историю изменений",
        infoEn: "Hold an edited message and choose “Edit History” to see what it was like before.",
        infoRu: "Удерживай изменённое сообщение и выбери «История изменений», чтобы увидеть, что было написано раньше.")
    rows.note("Only what this iPhone has already received is kept.", "Сохраняется только то, что iPhone уже получил.")

    rows.header("Disappearing photos and videos", "Исчезающие фото и видео")
    rows.toggle(settings, \.keepOnce, "Keep disappearing photos", "Не сжигать исчезающие фото",
        infoEn: "Photos and videos for one view, 3 or 10 seconds stay in the chat, and you can open them again. The sender does not see that you opened them until you hold the photo and choose “Burn”.",
        infoRu: "Фото и видео на один просмотр, на 3 или 10 секунд остаются в чате, их можно открывать снова. Отправитель не узнает, что ты смотрел(а), пока ты не удержишь фото и не выберешь «Сжечь».")
    rows.toggle(settings, \.burnOnce, "Burn after viewing", "Сжигать после просмотра",
        infoEn: "As soon as you open such a photo, it burns for the sender, as in the usual Telegram. With you it stays: faded and with a flame before the time.",
        infoRu: "Как только откроешь такое фото, у отправителя оно сгорит, как в обычном Telegram. А у тебя останется: потускнеет, и рядом со временем появится огонёк.", shown: settings.keepOnce)
    rows.toggle(settings, \.saveOnce, "Save them to Photos", "Сохранять их в галерею",
        infoEn: "A disappearing photo or video that you open is also saved to the photo library of the iPhone.",
        infoRu: "Когда откроешь исчезающее фото или видео, его копия появится в галерее iPhone.")
    rows.note("Secret chats keep their own timers. A photo that burned before stays burned: the server no longer has it.", "В секретных чатах таймеры работают как прежде. То, что сгорело раньше, вернуть нельзя: на сервере его уже нет.")

    rows.header("How deleted messages look", "Как выглядят удалённые")
    rows.toggle(settings, \.deletedFaded, "Translucent deleted messages", "Полупрозрачные удалённые",
        infoEn: "A deleted message fades a little, so you notice it at once.",
        infoRu: "Удалённое сообщение немного бледнеет, и его видно с первого взгляда.")
    rows.page(.mark, label: luxMarkTitle(settings.deletedMark, strings: rows.strings), "Mark", "Метка")
    rows.page(.markColor, label: luxMarkColorTitle(settings.markColor, strings: rows.strings), "Color of the mark", "Цвет метки", shown: !settings.deletedMark.isEmpty)
    rows.note("A chat that is already open changes when you open it again.", "Уже открытый чат изменится, когда откроешь его снова.")
}

private func luxFillMark(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Before the time of the message", "Перед временем сообщения")
    let marks = ["🗑", "✕", "👻", "🧹", rows.text("deleted", "удалено"), ""]
    for mark in marks {
        rows.add(.choice(title: luxMarkTitle(mark, strings: rows.strings), text: nil, checked: settings.deletedMark == mark, choice: .mark(mark)))
    }
}

private func luxFillMarkColor(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Color of the mark", "Цвет метки")
    for color in 0 ..< Int32(8) {
        rows.number(settings, \.markColor, color, title: luxMarkColorTitle(color, strings: rows.strings))
    }
    rows.note("Emoji keep their own colors, the word and the cross get this one.", "У эмодзи свои цвета, а слово и крестик станут такими.")
}

private func luxFillFilters(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Ads", "Реклама")
    rows.toggle(settings, \.hideAds, "Hide sponsored messages", "Скрывать рекламные сообщения",
        infoEn: "Removes the ads that Telegram puts into large channels.",
        infoRu: "Убирает рекламу, которую Telegram вставляет в большие каналы.")

    rows.header("Words", "Слова")
    rows.toggle(settings, \.filtersOn, "Message filters", "Фильтры сообщений",
        infoEn: "Hides messages with the words from your list: ads of casinos, giveaways, spoilers. Your own messages are never hidden.",
        infoRu: "Прячет сообщения со словами из твоего списка: казино, розыгрыши, спойлеры. Твои собственные сообщения не скрываются.")
    rows.page(.filterWords, label: "\(settings.filters.count)", "Filter list", "Список фильтров",
        infoEn: "One word or expression per line",
        infoRu: "По одному слову в строке",
        shown: settings.filtersOn)
    rows.toggle(settings, \.filtersInChats, "Filter groups and private chats too", "Фильтровать также группы и личные чаты",
        infoEn: "Without this the filters work only in channels.",
        infoRu: "Без этого фильтры работают только в каналах.",
        shown: settings.filtersOn)
    rows.toggle(settings, \.filtersIgnoreCase, "Ignore letter case", "Не учитывать регистр букв",
        infoEn: "“Casino”, “CASINO” and “casino” are the same word.",
        infoRu: "«Казино», «КАЗИНО» и «казино» считаются одним словом.",
        shown: settings.filtersOn)
}

private func luxFillFilterWords(_ rows: inout LuxRows, _ state: LuxPageState) {
    rows.header("Filter list", "Список фильтров")
    rows.add(.words(text: state.words, placeholder: rows.text("casino\ngiveaway", "казино\nрозыгрыш")))
    rows.note(
        "One word or expression per line. Regular expressions work too: “loan|credit” hides both words, “\\d+% off” hides any discount.",
        "По одному слову или выражению в строке. Можно писать и регулярные выражения: «кредит|займ» скроет оба слова, «скидка \\d+%» скроет любую скидку."
    )
}

private func luxFillGeneral(_ rows: inout LuxRows, _ state: LuxPageState) {
    let settings = state.settings
    rows.header("Profile", "Профиль")
    rows.toggle(settings, \.hidePhone, "Hide my phone number", "Скрыть мой номер телефона",
        infoEn: "Your number disappears from the screen of this iPhone, in case somebody looks over your shoulder. Who sees it in Telegram is set in Privacy.",
        infoRu: "Номер исчезнет с экрана этого iPhone, если кто-то смотрит через плечо. Кому он виден в самом Telegram, выбирается в «Конфиденциальности».")
    rows.toggle(settings, \.showId, "Show ID in profiles", "Показывать ID в профилях",
        infoEn: "The number Telegram gives to every person, group and channel. A username can be changed, an ID cannot.",
        infoRu: "Номер, который Telegram даёт каждому человеку, группе и каналу. Имя пользователя можно сменить, а ID остаётся навсегда.")

    rows.page(.traces, "What others see", "Что видят другие",
        infoEn: "Name of the phone, place, proxy",
        infoRu: "Название телефона, место, прокси")

    rows.header("LuxGram sign", "Значок LuxGram")
    rows.add(.badge(title: rows.text("Sign next to my name", "Значок возле моего имени"), text: rows.text("Others with LuxGram will see its icon next to your name. In other apps the name looks as before.", "Люди с LuxGram увидят возле твоего имени его значок. В других приложениях имя выглядит как раньше."), value: state.badge))
    rows.toggle(settings, \.showBadges, "Show who has LuxGram", "Показывать, у кого LuxGram",
        infoEn: "The icon next to the names of those who switched it on: in the list of chats, in chats and in profiles.",
        infoRu: "Значок возле имени тех, кто его включил: в списке чатов, в переписке и в профиле.")
    rows.note("The sign works through an invisible mark at the end of your name and bio. For your contacts it is found in the bio, after the chat or the profile was opened.", "Значок держится на невидимой метке в конце имени и раздела «О себе». У твоих контактов он находится по разделу «О себе», после того как открыт чат или профиль.")

    rows.header("Premium", "Premium")
    rows.toggle(settings, \.showPremium, "Behave as with Premium", "Вести себя как с Premium",
        infoEn: "Opens what works in the phone itself. What the servers of Telegram check, stays closed, and nobody else sees a star at your name. It changes after LuxGram is closed and opened again.",
        infoRu: "Открывает то, что работает в самом телефоне. Что проверяют серверы Telegram, останется закрытым, и звезды возле твоего имени другие не увидят. Заработает, когда закроешь и снова откроешь LuxGram.")

    rows.header("Numbers and time", "Числа и время")
    rows.toggle(settings, \.exactNumbers, "Exact numbers", "Точные числа",
        infoEn: "12 437 instead of 12.4K: views, members, reactions.",
        infoRu: "12 437 вместо 12,4K: просмотры, участники, реакции.")
    rows.toggle(settings, \.seconds, "Seconds in message time", "Секунды во времени сообщений",
        infoEn: "14:05:32 instead of 14:05 on every message.",
        infoRu: "У каждого сообщения будет 14:05:32 вместо 14:05.")

    rows.header("Notifications", "Уведомления")
    rows.toggle(settings, \.watch, "Look for messages while LuxGram is closed", "Проверять сообщения, когда LuxGram закрыт",
        infoEn: "Apple gives instant notifications only to apps signed with a paid developer account. Without it LuxGram looks for new messages itself when iOS allows it, so they come late. In the settings of the iPhone, “Background App Refresh” has to be on, and LuxGram must not be swiped out of the list of open apps.",
        infoRu: "Мгновенные уведомления Apple даёт только приложениям с платной подписью разработчика. Без неё LuxGram сам проверяет новые сообщения, когда iOS разрешает, поэтому они приходят с опозданием. В настройках iPhone должно быть включено «Обновление контента», и не смахивай LuxGram из списка открытых приложений.")

    rows.header("Archive", "Архив")
    rows.add(.archive(title: rows.text("Hide the archive", "Скрыть архив"), text: rows.text("The archive is no longer above the chats. Pull the list down to see it.", "Строка «Архив» пропадёт из списка чатов. Чтобы увидеть её, потяни список вниз."), value: state.hidesArchive))
    rows.toggle(settings, \.keepArchived, "Don't unarchive by a swipe", "Не возвращать из архива свайпом",
        infoEn: "A swipe inside the archive no longer brings a chat back to the main list by accident.",
        infoRu: "Случайный свайп внутри архива больше не вернёт чат в общий список.")

    rows.header("Calls and voice messages", "Звонки и голосовые")
    rows.toggle(settings, \.askBeforeCall, "Ask before calling", "Спрашивать перед звонком",
        infoEn: "An accidental tap on the handset won't call anybody: first the app asks.",
        infoRu: "Случайное нажатие на трубку никому не позвонит: сначала появится вопрос.")
    rows.toggle(settings, \.onlySpeaker, "Voice messages only from the speaker", "Голосовые только через динамик",
        infoEn: "If you raise the phone to your ear or cover the sensor, the sound won't move to the earpiece and the screen won't go dark.",
        infoRu: "Если поднести телефон к уху или закрыть датчик, звук не уйдёт в разговорный динамик и экран не погаснет.")
}

private func luxFillLook(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Style", "Стиль")
    rows.page(.styles, label: luxStyleTitle(settings, strings: rows.strings), "Change style", "Изменить стиль",
        infoEn: "Ten ready looks in one tap",
        infoRu: "Десять готовых оформлений")
    rows.toggle(settings, \.sleigh, "Santa's sleigh between accounts", "Сани Деда Мороза при смене аккаунта",
        infoEn: "Santa flies by in his sleigh and pulls an arc of liquid glass over the screen: before it is the old account, behind it the new one. The phone trembles a little. Two quick taps on the “Settings” tab go to the next account.",
        infoRu: "Дед Мороз пролетает на санях и тянет за собой дугу жидкого стекла: перед ней старый аккаунт, за ней уже новый. Телефон слегка вибрирует. Два быстрых нажатия на вкладку «Настройки» переключают на следующий аккаунт.")
    rows.page(.motion, label: (LuxMotion(rawValue: settings.motion) ?? .off).title(rows.strings), "Moving background", "Анимированный фон",
        infoEn: "Northern lights, fireflies, sakura and others",
        infoRu: "Северное сияние, светлячки, сакура и другие")
    rows.page(.font, label: settings.font.isEmpty ? rows.text("Usual", "Обычный") : settings.font, "Font", "Шрифт")
    rows.toggle(settings, \.noGlass, "Plain panels without glass", "Панели без стекла",
        infoEn: "If text on the glass is hard to read. It changes after LuxGram is closed and opened again.",
        infoRu: "Если на стекле плохо видно текст. Поменяется, когда закроешь и снова откроешь LuxGram.")
    rows.toggle(settings, \.snow, "Falling snow in the “Snowfall” style", "Падающий снег в стиле «Снежок»",
        infoEn: "Snow falls over all pages of the app. Uses a little more battery.",
        infoRu: "Снег идёт поверх всех страниц приложения. Тратит чуть больше батареи.")

    rows.header("Corners of avatars", "Закругление аватарок")
    let corners = settings.avatarCorners
    let cornersText = corners <= 0 ? rows.text("Square", "Квадрат") : (corners >= 100 ? rows.text("Circle", "Круг") : "\(corners)%")
    rows.add(.slider(LuxSlider(value: max(0, min(100, corners)), minimum: 0, maximum: 100, left: rows.text("Square", "Квадрат"), right: rows.text("Circle", "Круг"), text: cornersText, showsCorners: true), key: \.avatarCorners))
    rows.note("One shape for avatars in the list of chats and in chats. Those already on the screen change when it is opened again.", "Одна форма для аватарок в списке чатов и в переписке. Те, что уже на экране, поменяются, когда откроешь его снова.")

    rows.header("Main screen", "Главный экран")
    rows.page(.tabs, "Bottom tabs", "Нижние вкладки",
        infoEn: "Remove what you don't need and put the rest in your order",
        infoRu: "Убрать лишние и расставить остальные по-своему")
    rows.toggle(settings, \.noStories, "Hide stories", "Скрыть истории",
        infoEn: "The circles with stories disappear from the main screen. In the profile of a person they stay.",
        infoRu: "Кружочки с историями пропадут с главного экрана. В профиле человека они останутся.")
    rows.toggle(settings, \.noWriteButton, "Hide the write button", "Скрыть кнопку с карандашом",
        infoEn: "Removes the button above the chat list. A new chat can be started from the search.",
        infoRu: "Убирает кнопку над списком чатов. Начать новый чат можно через поиск.")

    rows.header("Folders", "Папки")
    rows.add(.button(title: rows.text("Set up folders", "Настроить папки"), text: rows.text("Add, remove, rename and reorder them", "Добавить, убрать, переименовать, поменять порядок"), action: .folders))
    rows.toggle(settings, \.moreFolders, "More folders than usual", "Больше папок, чем обычно",
        infoEn: "LuxGram itself doesn't limit their number. Whether one more is saved, the server of Telegram decides.",
        infoRu: "LuxGram не ограничивает их число. Сохранится ли ещё одна, решает сервер Telegram.")
    rows.toggle(settings, \.folderTags, "Folder tags in the chat list", "Теги папок в списке чатов",
        infoEn: "Every chat shows the names of its folders. Without Premium.",
        infoRu: "У каждого чата видны названия его папок. Без Premium.")
    rows.toggle(settings, \.noAllChats, "Hide the “All Chats” folder", "Скрыть папку «Все чаты»",
        infoEn: "Only your own folders stay at the top.",
        infoRu: "Сверху останутся только твои папки.")
    rows.toggle(settings, \.noTabCounters, "Hide counters on folders", "Скрыть счётчики на папках",
        infoEn: "The names of the folders stay without the number of unread chats.",
        infoRu: "На папках останутся только названия, без числа непрочитанных чатов.")
    rows.toggle(settings, \.noTabsBar, "Hide the tabs bar", "Скрыть панель вкладок",
        infoEn: "The folder tabs at the top disappear completely, only the chat list stays.",
        infoRu: "Полоса вкладок сверху полностью исчезает, остаётся только список чатов.")

    rows.header("Messages", "Сообщения")
    rows.toggle(settings, \.noTails, "Messages without tails", "Сообщения без хвостиков",
        infoEn: "Bubbles become even rounded rectangles.",
        infoRu: "Пузыри сообщений станут ровными скруглёнными прямоугольниками.")
}

private func luxFillTabs(_ rows: inout LuxRows, _ state: LuxPageState) {
    let tabs = LuxTabs.available(state.settings.tabs, offer: state.tabsOffer)
    rows.header("Order", "Порядок")
    rows.add(.tabs(tabs.filter { $0.isShown }.map { $0.tab }))
    rows.note("Drag a tab left or right. The bar of the main screen changes at once.", "Перетащи вкладку влево или вправо. Панель на главном экране поменяется сразу.")

    rows.header("Tabs", "Вкладки")
    for tab in tabs {
        rows.add(.tab(tab))
    }
    rows.note("Chats and Settings always stay: nothing else leads to them. This page also opens with a long press on any tab.", "«Чаты» и «Настройки» остаются всегда: иначе в них не попасть. Эту страницу открывает и долгое нажатие на любую вкладку.")

    rows.gap()
    rows.add(.dangerous(title: rows.text("As in Telegram", "Вернуть как в Telegram"), action: .resetTabs), shown: !state.settings.tabs.isEmpty)
}

private func luxFillStyles(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.gap()
    rows.add(.styles(selected: Int(settings.style)))
    rows.note(
        "Tap a style, and the whole app changes at once. After it everything can still be changed in Appearance.",
        "Нажми на стиль, и всё приложение меняется сразу. После него всё можно поправить в разделе «Оформление»."
    )
}

private func luxFillChats(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Sticker size", "Размер стикеров")
    rows.add(.slider(LuxSlider(value: max(50, min(140, settings.stickerSize)), minimum: 50, maximum: 140, left: rows.text("Small", "Мелкие"), right: rows.text("Large", "Крупные"), text: "\(settings.stickerSize)%", showsCorners: false), key: \.stickerSize))
    rows.toggle(settings, \.noStickerTime, "Hide time on stickers", "Скрыть время на стикерах",
        infoEn: "The plate with the time and ticks no longer covers the picture.",
        infoRu: "Плашка со временем и галочками больше не закрывает картинку.")
    rows.toggle(settings, \.moreStickers, "200 recent stickers", "200 недавних стикеров",
        infoEn: "The “Recent” tab remembers up to 200 stickers instead of 20.",
        infoRu: "Вкладка «Недавние» запомнит до 200 стикеров вместо 20.")

    rows.header("Messages", "Сообщения")
    rows.toggle(settings, \.editedIcon, "A pencil instead of “edited”", "Карандаш вместо «изменено»",
        infoEn: "A small ✎ next to the time takes less room than the word.",
        infoRu: "Рядом со временем будет маленький значок ✎: он занимает меньше места, чем слово.")
    rows.toggle(settings, \.noReactions, "Hide reactions", "Скрыть реакции",
        infoEn: "Reactions under messages are not shown. You can still send yours.",
        infoRu: "Реакции под сообщениями не показываются. Поставить свою всё равно можно.")
    rows.toggle(settings, \.noShare, "Hide the share button", "Скрыть кнопку «Поделиться»",
        infoEn: "The round arrow next to posts of channels disappears. Forwarding stays in the message menu.",
        infoRu: "Пропадёт круглая стрелка рядом с записями каналов. Переслать можно через меню сообщения.")
    rows.toggle(settings, \.noGreeting, "No greeting sticker", "Без стикера-приветствия",
        infoEn: "An empty chat opens without the large sticker that offers to say hello.",
        infoRu: "Пустой чат откроется без большого стикера, который предлагает поздороваться.")

    rows.header("Typing", "Ввод сообщения")
    rows.toggle(settings, \.mentionComma, "Comma after a mention", "Запятая после упоминания",
        infoEn: "Pick a person from the list after @ and get “Anna, ” ready to go on writing.",
        infoRu: "Выбираешь человека из списка после @, и сразу получается «Аня, »: можно писать дальше.")
    rows.toggle(settings, \.scrollHidesKeyboard, "Hide the keyboard when scrolling", "Прятать клавиатуру при прокрутке",
        infoEn: "Scroll the messages and the keyboard goes away by itself.",
        infoRu: "Начинаешь листать сообщения, и клавиатура сама убирается.")
    rows.toggle(settings, \.noSendAs, "Hide “Send as”", "Скрыть «Отправить как»",
        infoEn: "In some groups the input field has a round button that chooses who writes: you or your channel. This removes it.",
        infoRu: "В некоторых группах у поля ввода есть кружок с выбором, от чьего имени писать: от себя или от своего канала. Он исчезнет.")

    rows.header("Double tap on a message", "Двойное нажатие на сообщение")
    let titles = [rows.text("Reaction", "Реакция"), rows.text("Nothing", "Ничего"), rows.text("Reply", "Ответить"), rows.text("Copy text", "Копировать текст"), rows.text("Edit my message", "Изменить своё сообщение")]
    for (index, title) in titles.enumerated() {
        rows.number(settings, \.doubleTap, Int32(index), title: title)
    }

    rows.header("Swipes", "Свайпы")
    rows.toggle(settings, \.noSwipeReply, "Don't reply by a swipe", "Не отвечать свайпом",
        infoEn: "A swipe on a message to the left does nothing. Reply from the message menu.",
        infoRu: "Свайп по сообщению влево перестанет открывать ответ. Ответить можно через меню сообщения.")
    rows.toggle(settings, \.noNextChannel, "Don't jump to the next channel", "Не переходить к следующему каналу",
        infoEn: "Pulling up at the end of a channel no longer opens the next one with unread posts.",
        infoRu: "Если потянуть вверх в конце канала, следующий непрочитанный канал больше не откроется.")

    rows.header("In the menu of a message", "В меню сообщения")
    let count = LuxMenuItem.allCases.count
    let shown = LuxMenuItem.allCases.filter({ !settings.hiddenMenuItems.contains($0.rawValue) }).count
    rows.page(.menu, label: "\(shown)" + rows.text(" of ", " из ") + "\(count)", "Choose the items", "Выбрать пункты меню",
        infoEn: "Keep only what you need",
        infoRu: "Оставь только нужное")

    rows.header("Forwarding", "Пересылка")
    rows.toggle(settings, \.allowCopying, "Allow forwarding and copying everywhere", "Разрешить пересылку и копирование везде",
        infoEn: "Select, copy, save and forward even where the author forbade it, your own groups included. Telegram refuses a real forward from such a chat, so LuxGram sends a copy with the name of the author in the first line.",
        infoRu: "Выделяй, копируй, сохраняй и пересылай даже там, где автор это запретил, в том числе в своих группах. Настоящую пересылку из такого чата Telegram не пропускает, поэтому LuxGram отправляет копию и пишет имя автора первой строкой.")
}

private func luxFillMenu(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Preview", "Предпросмотр")
    rows.add(.menuPreview(hidden: settings.hiddenMenuItems))
    rows.header("Items of the menu", "Выбрать пункты меню")
    for item in LuxMenuItem.allCases {
        rows.add(.menuItem(item, visible: !settings.hiddenMenuItems.contains(item.rawValue)))
    }
    if settings.hiddenMenuItems.count >= LuxMenuItem.allCases.count {
        rows.note("No items are left, the menu will not open.", "Пунктов не осталось, меню не откроется.")
    } else {
        rows.note("Telegram shows an item only where it makes sense.", "Telegram показывает пункт только там, где он имеет смысл.")
    }
}

private func luxFillMedia(_ rows: inout LuxRows, _ state: LuxPageState) {
    let settings = state.settings
    rows.header("Sending", "Отправка")
    rows.toggle(settings, \.sendOriginal, "Always send in OS quality", "Всегда отправлять в качестве OS",
        infoEn: "The original goes without any compression. A video stays a video, a photo arrives as a file, because Telegram always recompresses pictures sent the usual way. What you changed in the editor goes as usual.",
        infoRu: "Уходит исходный файл без сжатия. Видео остаётся видео, а фото приходит файлом: обычные фотографии сервер Telegram всегда пережимает. То, что изменишь в редакторе, уйдёт как обычно.")
    rows.add(.highQuality(title: rows.text("Photos in high quality", "Фото в высоком качестве"), text: rows.text("Photos are sent in HD every time, there is no need to choose it for each one.", "Фото всегда уходят в HD, не нужно включать это для каждого."), value: state.highQualityPhotos))
    rows.toggle(settings, \.cleanFiles, "Remove the date and place of shooting", "Убирать дату и место съёмки",
        infoEn: "Also when photos and videos are sent as files. The picture and the sound stay untouched, your own files in the gallery don't change.",
        infoRu: "Даже если отправлять фото и видео файлом. Картинка и звук остаются нетронутыми, сами снимки в галерее не меняются.")
    rows.toggle(settings, \.oldNetwork, "The previous connection module", "Прежний сетевой модуль",
        infoEn: "Try it when voice messages or round videos are sent slowly or not at all. It works after LuxGram is closed and opened again.",
        infoRu: "Попробуй, если голосовые или кружки отправляются медленно или не уходят. Заработает, когда закроешь и снова откроешь LuxGram.")
    rows.add(.button(title: rows.text("Check sending", "Проверить отправку"), text: rows.text("Shows whether files get through to Telegram", "Покажет, доходят ли файлы до Telegram"), action: .checkSending))

    rows.header("Camera", "Камера")
    rows.toggle(settings, \.noGalleryCamera, "No live camera in the gallery", "Не включать камеру в галерее",
        infoEn: "Under the paper clip there is only a button of the camera. It turns on when you tap it and doesn't use the battery before.",
        infoRu: "Под скрепкой останется только кнопка камеры. Камера включится, когда нажмёшь, а до этого не тратит батарею.")

    rows.header("Rewinding step of a video", "Шаг перемотки видео")
    for step in luxSeekSteps {
        rows.number(settings, \.seekStep, step, title: step == 60 ? rows.text("1 minute", "1 минута") : "\(step)" + rows.text(" s", " сек."))
    }
}

private func luxFillVoice(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("In voice and video messages", "В голосовых и кружках")
    for voice in luxVoices {
        rows.number(settings, \.voice, voice, title: luxVoiceName(voice, strings: rows.strings))
    }
    rows.note(
        "An artificial voice says your words. Your own voice isn't in the message at all, so no program can bring it back. The words, the accent and the way you speak stay, people who know you well may guess. The voice can also be chosen while recording, with the mask over the microphone.",
        "Твои слова произносит искусственный голос. Твоего настоящего голоса в сообщении нет совсем, поэтому его не вернуть никакой программой. Слова, акцент и манера речи остаются, близкие могут догадаться. Голос можно сменить и во время записи, кнопкой с маской над микрофоном."
    )
}

/// How the next video message goes and what a minute of it weighs.
private func luxRoundSummary(_ settings: LuxSettings, strings: PresentationStrings) -> String {
    let side = settings.roundVideoSide
    let bitrate = settings.roundVideoBitrate(side: side, duration: 60.0)
    let megabytes = max(1, Int((Double(bitrate + 64_000) * 60.0 / 8.0 / 1_000_000.0).rounded()))
    let quality = "\(luxRoundSideTitle(Int32(side))), \(settings.roundVideoFps)"
    let speed = luxRoundBitrateTitle(Int32((Double(bitrate) / 10_000.0).rounded()) * 10, strings: strings)
    return luxString(
        strings,
        en: "Now: \(quality) frames, \(speed), a minute takes about \(megabytes) MB.",
        ru: "Сейчас: \(quality) кадров, \(speed), минута весит примерно \(megabytes) МБ."
    )
}

private func luxFillRound(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Shape", "Форма")
    rows.add(.choice(title: rows.text("Circle", "Кружочек"), text: rows.text("up to 640p", "до 640p"), checked: !settings.roundSquare, choice: .shape(square: false)))
    rows.add(.choice(title: rows.text("Square", "Квадрат"), text: rows.text("up to 4K", "до 4K"), checked: settings.roundSquare, choice: .shape(square: true)))
    rows.note(
        "Telegram keeps a video round only up to 640p and about 10 MB, in any app. A square goes as an ordinary video, there is no such limit.",
        "Telegram оставляет видео круглым, только если оно не больше 640p и примерно 10 МБ, в любом приложении. Квадрат уходит обычным видео, у него такого предела нет."
    )

    rows.header("Resolution", "Разрешение")
    for side in luxRoundSides {
        let isLarge = side > Int32(LuxSettings.circleSide)
        rows.add(.choice(title: luxRoundSideTitle(side), text: isLarge ? rows.text("square", "квадратом") : nil, checked: settings.roundSide == side, choice: .side(side)))
    }

    rows.header("Frames per second", "Кадров в секунду")
    rows.number(settings, \.roundFps, 30, title: "30")
    rows.number(settings, \.roundFps, 60, title: "60")
    rows.note("With 60 the motion is smoother. In 4K there are always 30.", "При 60 движение плавнее. В 4K всегда 30.")

    rows.header("Bitrate", "Битрейт")
    rows.page(.roundBitrate, label: luxRoundBitrateTitle(settings.roundBitrate, strings: rows.strings), "Bitrate", "Битрейт")
    rows.add(.note(luxRoundSummary(settings, strings: rows.strings)))

    rows.header("Camera", "Камера")
    rows.toggle(settings, \.roundSteady, "Stabilization", "Стабилизация",
        infoEn: "Removes the shaking of the hand, the one built into the iPhone.",
        infoRu: "Убирает дрожание рук, работает встроенная в iPhone.")
    rows.toggle(settings, \.roundInfo, "Recording details above the video", "Данные съёмки над видео",
        infoEn: "Time, quality, frames, bitrate, size when sent and stabilization. Only you see them, they are not in the video.",
        infoRu: "Секунда записи, качество, кадры, битрейт, вес при отправке и стабилизация. Видишь только ты, на само видео они не попадают.")
    rows.toggle(settings, \.roundExposure, "Exposure slider under the video", "Ползунок яркости под видео",
        infoEn: "To the left the camera takes less light, so a lamp or a window is no longer a white spot. To the right a dark picture gets brighter.",
        infoRu: "Влево камера берёт меньше света, и лампа или окно перестают быть белым пятном. Вправо тёмная картинка светлеет.")
    rows.toggle(settings, \.roundZoom, "Zoom slider under the video", "Ползунок зума под видео",
        infoEn: "To the right the picture comes closer. Two fingers on the video move the slider too.",
        infoRu: "Вправо ближе. Два пальца на видео тоже двигают ползунок.")
    rows.toggle(settings, \.roundFromGallery, "Round videos from the gallery", "Кружочки из галереи",
        infoEn: "Choose one video under the paper clip and open the ⋯ menu: “Send as a round video” is there. LuxGram takes the middle of the picture and the first minute.",
        infoRu: "Выбери одно видео под скрепкой и открой меню ⋯: там есть «Отправить кружочком». LuxGram возьмёт середину кадра и первую минуту.")
    rows.toggle(settings, \.roundRear, "Start with the rear camera", "Начинать с основной камеры",
        infoEn: "Video messages are recorded with the rear camera at first. You can still switch while recording.",
        infoRu: "Кружочки сразу снимаются на основную камеру. Во время записи её можно переключить.")
}

private func luxFillRoundBitrate(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Bitrate", "Битрейт")
    for bitrate in luxRoundBitrates {
        rows.number(settings, \.roundBitrate, bitrate, title: luxRoundBitrateTitle(bitrate, strings: rows.strings))
    }
    rows.note(
        "How much data every second of the video gets. For a circle LuxGram takes less when the recording is long, so that it fits into 10 MB. A square goes with the bitrate you choose.",
        "Сколько данных достаётся каждой секунде видео. У длинного кружка LuxGram берёт меньше, чтобы он уместился в 10 МБ. Квадрат уходит с тем битрейтом, который ты выбрал(а)."
    )
    rows.add(.note(luxRoundSummary(settings, strings: rows.strings)))
}

private func luxFillMotion(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Background", "Фон")
    for motion in LuxMotion.allCases {
        rows.number(settings, \.motion, motion.rawValue, title: motion.title(rows.strings))
    }
    rows.note(
        "It moves over all pages of LuxGram, in any style, and lets everything through that you tap. When you don't touch the phone for a while, it stops. It isn't there in the low power mode, and while it moves, it uses a little more battery.",
        "Движется поверх всех страниц LuxGram, в любом стиле, и не мешает нажимать. Если долго не трогать телефон, остановится. В режиме энергосбережения его нет, а пока он движется, батарея тратится чуть быстрее."
    )
}

private func luxFillFont(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("Font", "Шрифт")
    rows.add(.choice(title: rows.text("The usual one", "Обычный"), text: nil, checked: settings.font.isEmpty, choice: .font("")))
    for family in Font.luxFamilies() {
        rows.add(.choice(title: family, text: nil, checked: settings.font == family, choice: .font(family)))
    }
    rows.note("The new font is there after LuxGram is closed and opened again.", "Новый шрифт появится, когда закроешь и снова откроешь LuxGram.")
}

private func luxFillTraces(_ rows: inout LuxRows, _ settings: LuxSettings) {
    rows.header("In the list of devices", "В списке устройств")
    rows.add(.input(title: rows.text("Phone", "Телефон"), placeholder: rows.text("as it is", "как есть"), text: settings.deviceName, key: \.deviceName))
    rows.add(.input(title: rows.text("System", "Система"), placeholder: rows.text("as it is", "как есть"), text: settings.deviceSystem, key: \.deviceSystem))
    rows.note(
        "Telegram shows these names in “Devices”, in this account and nowhere else. They change after LuxGram is closed and opened again.",
        "Под этими названиями телефон виден в разделе «Устройства» твоего аккаунта, больше нигде. Поменяются, когда закроешь и снова откроешь LuxGram."
    )

    rows.header("Place", "Место")
    rows.toggle(settings, \.otherPlace, "Another place on the map", "Другое место на карте",
        infoEn: "When you send your location, LuxGram takes the point you have chosen and not the one where you are.",
        infoRu: "Когда отправляешь геопозицию, LuxGram берёт выбранную точку, а не ту, где ты находишься.")
    var place: String?
    if settings.otherLatitude != 0.0 || settings.otherLongitude != 0.0 {
        place = String(format: "%.4f, %.4f", settings.otherLatitude, settings.otherLongitude)
    }
    rows.add(.button(title: rows.text("Choose the point", "Выбрать точку"), text: place ?? rows.text("Not chosen yet", "Ещё не выбрана"), action: .place), shown: settings.otherPlace)

    rows.header("Proxy", "Прокси")
    rows.toggle(settings, \.privateDns, "Private DNS", "Защищённый DNS",
        infoEn: "The network of your provider doesn't learn which proxy you use: its address is asked for over an encrypted connection.",
        infoRu: "Провайдер не узнает, каким прокси ты пользуешься: его адрес запрашивается через зашифрованное соединение.")
    rows.add(.input(title: rows.text("Server", "Сервер"), placeholder: LuxDns.usualServer, text: settings.dnsServer, key: \.dnsServer), shown: settings.privateDns)
    rows.note("This is not a valid address. It has to begin with https://", "Такой адрес не подойдёт. Он должен начинаться с https://", shown: settings.privateDns && LuxDns.server(settings.dnsServer) == nil)
}

private func luxFillOther(_ rows: inout LuxRows) {
    rows.header("New versions", "Новые версии")
    rows.add(.button(title: rows.text("Check for a new version", "Проверить обновление"), text: rows.text("Installed: ", "Стоит версия ") + luxVersion() + rows.text(". Opens the page of LuxGram on GitHub.", ". Откроется страница LuxGram на GitHub."), action: .checkUpdate))

    rows.header("Settings of LuxGram", "Настройки LuxGram")
    rows.add(.button(title: rows.text("Share or save the settings", "Поделиться или сохранить"), text: rows.text("Send the file with your settings to a friend or keep it. Accounts and chats are not in it.", "Отправь файл со своими настройками другу или сохрани его. Аккаунтов и переписки в нём нет."), action: .share))
    rows.add(.button(title: rows.text("Save with a password", "Сохранить с паролем"), text: rows.text("A copy for yourself: nobody can read it without the password. The ghost modes of single chats are in it too.", "Копия для себя: без пароля её никто не прочитает. В ней есть и призрак для отдельных чатов."), action: .shareSealed))
    rows.add(.button(title: rows.text("Restore from a file", "Восстановить из файла"), text: rows.text("Choose a file saved here before.", "Выбери файл, сохранённый здесь раньше."), action: .restore))

    rows.header("Safety", "Безопасность")
    if let previous = LuxStarts.previous {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: rows.text("en_US", "ru_RU"))
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        rows.add(.note(rows.text("LuxGram was started before this on ", "Прошлый запуск LuxGram: ") + formatter.string(from: previous) + rows.text(". If it wasn't you, somebody had your phone.", ". Если это не ты, кто-то брал твой телефон.")))
    } else {
        rows.note("The time of the previous start of LuxGram will be here.", "Здесь будет время прошлого запуска LuxGram.")
    }

    rows.gap()
    rows.add(.dangerous(title: rows.text("Reset the settings", "Сбросить настройки"), action: .reset))
    rows.note(
        "Everything returns to how it was after installation. Saved deleted messages and the edit history stay.",
        "Всё вернётся к виду после установки. Сохранённые удалённые сообщения и история изменений останутся."
    )
}
