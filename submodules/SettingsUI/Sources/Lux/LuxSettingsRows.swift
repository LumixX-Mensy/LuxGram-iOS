import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import ItemListUI

/// The pages of the LuxGram settings, the same ones as on Android.
enum LuxPage: Equatable {
    case main
    case ghost
    case spy
    case mark
    case markColor
    case filters
    case filterWords
    case general
    case look
    case styles
    case tabs
    case chats
    case menu
    case media
    case voice
    case round
    case roundBitrate
    case motion
    case font
    case traces
    case other
}

/// What the rows do besides changing a value.
enum LuxAction: Equatable {
    case card(Int)
    case ghost(Bool)
    case archive(Bool)
    case badge(Bool)
    case highQuality(Bool)
    case style(Int)
    case words(String)
    case folders
    case resetTabs
    case channel
    case checkUpdate
    case checkSending
    case share
    case shareSealed
    case restore
    case place
    case reset
}

/// One of several answers, a tap chooses it.
enum LuxChoice: Equatable {
    case number(Int32, WritableKeyPath<LuxSettings, Int32>)
    case mark(String)
    case shape(square: Bool)
    case side(Int32)
    case font(String)

    func apply(_ settings: LuxSettings) -> LuxSettings {
        var settings = settings
        switch self {
        case let .number(value, key):
            settings[keyPath: key] = value
        case let .mark(value):
            settings.deletedMark = value
        case let .shape(square):
            settings.roundSquare = square
            // Telegram keeps no larger circle.
            if !square && settings.roundSide > Int32(LuxSettings.circleSide) {
                settings.roundSide = Int32(LuxSettings.circleSide)
            }
        case let .side(value):
            settings.roundSide = value
            if value > Int32(LuxSettings.circleSide) {
                settings.roundSquare = true
            }
        case let .font(value):
            settings.font = value
        }
        return settings
    }
}

final class LuxArguments {
    let open: (LuxPage) -> Void
    let update: ((LuxSettings) -> LuxSettings) -> Void
    let run: (LuxAction) -> Void

    init(open: @escaping (LuxPage) -> Void, update: @escaping ((LuxSettings) -> LuxSettings) -> Void, run: @escaping (LuxAction) -> Void) {
        self.open = open
        self.update = update
        self.run = run
    }

    func set<T>(_ key: WritableKeyPath<LuxSettings, T>, _ value: T) {
        self.update({ settings in
            var settings = settings
            settings[keyPath: key] = value
            return settings
        })
    }
}

enum LuxRowKind: Equatable {
    case header(String)
    case note(String)
    case status(version: String, cards: [LuxStatusCard])
    case toggle(title: String, text: String?, value: Bool, key: WritableKeyPath<LuxSettings, Bool>)
    case ghost(title: String, text: String?, value: Bool)
    case archive(title: String, text: String?, value: Bool)
    case badge(title: String, text: String?, value: Bool)
    case highQuality(title: String, text: String?, value: Bool)
    case page(icon: LuxIcon?, title: String, text: String?, label: String, page: LuxPage)
    case button(title: String, text: String?, action: LuxAction)
    case dangerous(title: String, action: LuxAction)
    case choice(title: String, text: String?, checked: Bool, choice: LuxChoice)
    case slider(LuxSlider, key: WritableKeyPath<LuxSettings, Int32>)
    case words(text: String, placeholder: String)
    case input(title: String, placeholder: String, text: String, key: WritableKeyPath<LuxSettings, String>)
    case menuItem(LuxMenuItem, visible: Bool)
    case menuPreview(hidden: [String])
    case styles(selected: Int)
    case tabs([LuxTab])
    case tab(LuxTabState)
}

struct LuxRow: ItemListNodeEntry {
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
        case let .status(version, cards):
            return LuxHeaderItem(presentationData: presentationData, version: version, cards: cards, sectionId: self.section, action: { index in
                arguments.run(.card(index))
            })
        case let .toggle(title, text, value, key):
            return self.switchItem(presentationData: presentationData, title: title, text: text, value: value, updated: { value in
                arguments.set(key, value)
            })
        case let .ghost(title, text, value):
            return self.switchItem(presentationData: presentationData, title: title, text: text, value: value, updated: { value in
                arguments.run(.ghost(value))
            })
        case let .archive(title, text, value):
            return self.switchItem(presentationData: presentationData, title: title, text: text, value: value, updated: { value in
                arguments.run(.archive(value))
            })
        case let .badge(title, text, value):
            return self.switchItem(presentationData: presentationData, title: title, text: text, value: value, updated: { value in
                arguments.run(.badge(value))
            })
        case let .highQuality(title, text, value):
            return self.switchItem(presentationData: presentationData, title: title, text: text, value: value, updated: { value in
                arguments.run(.highQuality(value))
            })
        case let .page(icon, title, text, label, page):
            return self.disclosureItem(presentationData: presentationData, icon: icon, title: title, text: text, label: label, action: {
                arguments.open(page)
            })
        case let .button(title, text, action):
            return self.disclosureItem(presentationData: presentationData, icon: nil, title: title, text: text, label: "", action: {
                arguments.run(action)
            })
        case let .dangerous(title, action):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.run(action)
            })
        case let .choice(title, text, checked, choice):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, subtitle: text, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.update({ choice.apply($0) })
            })
        case let .slider(slider, key):
            return LuxSliderItem(presentationData: presentationData, slider: slider, sectionId: self.section, updated: { value in
                arguments.set(key, value)
            })
        case let .words(text, placeholder):
            return ItemListMultilineInputItem(presentationData: presentationData, systemStyle: .glass, text: text, placeholder: placeholder, maxLength: nil, sectionId: self.section, style: .blocks, capitalization: false, autocorrection: false, minimalHeight: 160.0, textUpdated: { value in
                arguments.run(.words(value))
            })
        case let .input(title, placeholder, text, key):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: title, textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), spacing: 12.0, clearType: .always, maxLength: 120, sectionId: self.section, textUpdated: { value in
                arguments.set(key, value)
            }, action: {})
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
        case let .menuPreview(hidden):
            return LuxMenuPreviewItem(presentationData: presentationData, hidden: hidden, sectionId: self.section)
        case let .styles(selected):
            return LuxStylesItem(presentationData: presentationData, selected: selected, sectionId: self.section, action: { index in
                arguments.run(.style(index))
            })
        case let .tabs(tabs):
            return LuxTabsItem(presentationData: presentationData, tabs: tabs, sectionId: self.section, moved: { tabs in
                LuxTabs.setOrder(tabs)
            })
        case let .tab(state):
            let theme = presentationData.theme
            let icon = generateTintedImage(image: luxTabIcon(state.tab), color: theme.list.itemAccentColor)
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: icon, title: luxTabTitle(state.tab, strings: presentationData.strings), value: state.isShown, enabled: !state.tab.isFixed, sectionId: self.section, style: .blocks, updated: { value in
                LuxTabs.turn(state.tab, value)
            })
        }
    }

    private func switchItem(presentationData: ItemListPresentationData, title: String, text: String?, value: Bool, updated: @escaping (Bool) -> Void) -> ListViewItem {
        return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, text: text, value: value, maximumNumberOfLines: 3, sectionId: self.section, style: .blocks, updated: updated)
    }

    /// The words under the title take as many lines as they need while nothing stands at the right side.
    private func disclosureItem(presentationData: ItemListPresentationData, icon: LuxIcon?, title: String, text: String?, label: String, action: @escaping () -> Void) -> ListViewItem {
        let image = icon.flatMap(luxIconImage)
        if let text, label.isEmpty {
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: image, title: title, label: text, labelStyle: .multilineDetailText, sectionId: self.section, style: .blocks, action: action)
        }
        return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: image, title: title, label: label, additionalDetailLabel: text, sectionId: self.section, style: .blocks, action: action)
    }
}

/// The rows of a page. A header or a gap starts a new block. A row keeps its number when another one before it is not
/// shown: the list changes a row in place and cannot make a note out of a switch.
struct LuxRows {
    let strings: PresentationStrings
    private(set) var rows: [LuxRow] = []
    private var section: ItemListSectionId = 0
    private var nextId: Int32 = 0

    init(strings: PresentationStrings) {
        self.strings = strings
    }

    func text(_ en: String, _ ru: String) -> String {
        return luxString(self.strings, en: en, ru: ru)
    }

    mutating func add(_ kind: LuxRowKind, shown: Bool = true) {
        if shown {
            self.rows.append(LuxRow(stableId: self.nextId, section: self.section, kind: kind))
        }
        self.nextId += 1
    }

    mutating func gap() {
        self.section += 1
    }

    mutating func header(_ en: String, _ ru: String, shown: Bool = true) {
        self.gap()
        self.add(.header(self.text(en, ru)), shown: shown)
    }

    mutating func note(_ en: String, _ ru: String, shown: Bool = true) {
        self.add(.note(self.text(en, ru)), shown: shown)
    }

    mutating func toggle(_ settings: LuxSettings, _ key: WritableKeyPath<LuxSettings, Bool>, _ en: String, _ ru: String, infoEn: String, infoRu: String, shown: Bool = true) {
        self.add(.toggle(title: self.text(en, ru), text: self.text(infoEn, infoRu), value: settings[keyPath: key], key: key), shown: shown)
    }

    mutating func page(_ page: LuxPage, icon: LuxIcon? = nil, label: String = "", _ en: String, _ ru: String, infoEn: String? = nil, infoRu: String? = nil, shown: Bool = true) {
        var text: String?
        if let infoEn, let infoRu {
            text = self.text(infoEn, infoRu)
        }
        self.add(.page(icon: icon, title: self.text(en, ru), text: text, label: label, page: page), shown: shown)
    }

    mutating func number(_ settings: LuxSettings, _ key: WritableKeyPath<LuxSettings, Int32>, _ value: Int32, title: String, text: String? = nil) {
        self.add(.choice(title: title, text: text, checked: settings[keyPath: key] == value, choice: .number(value, key)))
    }
}
