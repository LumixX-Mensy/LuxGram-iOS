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
import ChatListUI
import LegacyMediaPickerUI
import PromptUI
import OverlayStatusController
import LocationUI
import CoreLocation

/// Telegram's own switch of HD photos: what was chosen for the last photo is taken for the next one.
private let luxHighQualityKey = "TG_photoHighQuality_v0"

/// The settings of LuxGram, opened from Telegram's own ones.
public func luxSettingsController(context: AccountContext) -> ViewController {
    return luxPageController(context: context, page: .main)
}

/// The editor of the tabs at the bottom, opened from the menu of a tab.
public func luxTabsController(context: AccountContext) -> ViewController {
    return luxPageController(context: context, page: .tabs)
}

private func luxFilterLines(_ text: String) -> [String] {
    return text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

private func luxPageController(context: AccountContext, page: LuxPage) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?
    var openLinkImpl: ((String) -> Void)?

    let words = ValuePromise<String>(LuxSettingsStore.shared.current.filters.joined(separator: "\n"), ignoreRepeated: true)
    let highQuality = ValuePromise<Bool>(UserDefaults.standard.bool(forKey: luxHighQualityKey), ignoreRepeated: true)

    let update: ((LuxSettings) -> LuxSettings) -> Void = { f in
        LuxSettingsStore.shared.update(f)
    }

    let run: (LuxAction) -> Void = { action in
        let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
        switch action {
        case let .card(index):
            update({ settings in
                var settings = settings
                switch index {
                case 0:
                    settings = settings.withGhost(!settings.isGhost)
                case 1:
                    settings.keepDeleted = !settings.keepDeleted
                default:
                    settings.cleanFiles = !settings.cleanFiles
                }
                return settings
            })
        case let .ghost(value):
            update({ $0.withGhost(value) })
        case let .archive(value):
            let _ = updateChatArchiveSettings(engine: context.engine, { settings in
                var settings = settings
                settings.isHiddenByDefault = value
                return settings
            }).startStandalone()
        case let .badge(value):
            let turn: () -> Void = {
                let _ = (LuxBadge.turn(engine: context.engine, isOn: value)
                |> deliverOnMainQueue).startStandalone(next: { isDone in
                    if !isDone {
                        presentImpl?(luxAlert(context: context, text: luxString(strings, en: "Telegram didn't accept the change. Try again a little later.", ru: "Telegram не принял изменение. Попробуй чуть позже.")))
                    }
                })
            }
            if value {
                presentImpl?(textAlertController(context: context, title: luxString(strings, en: "Show the sign?", ru: "Показывать значок?"), text: luxString(strings, en: "LuxGram adds an invisible mark to your name and bio in Telegram. Everybody with LuxGram will see that you use it. The switch takes the mark away again.", ru: "LuxGram добавит невидимую метку к твоему имени и разделу «О себе» в Telegram. Все, у кого есть LuxGram, увидят, что ты им пользуешься. Выключишь, и метка исчезнет."), actions: [
                    TextAlertAction(type: .genericAction, title: strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .defaultAction, title: luxString(strings, en: "Show", ru: "Показывать"), action: turn)
                ]))
            } else {
                turn()
            }
        case let .highQuality(value):
            UserDefaults.standard.set(value, forKey: luxHighQualityKey)
            highQuality.set(value)
        case let .style(index):
            luxApplyStyle(context: context, index: index)
        case let .words(text):
            words.set(text)
            update({ settings in
                var settings = settings
                settings.filters = luxFilterLines(text)
                return settings
            })
        case .folders:
            pushImpl?(chatListFilterPresetListController(context: context, mode: .default))
        case .resetTabs:
            update({ settings in
                var settings = settings
                settings.tabs = []
                return settings
            })
        case .channel:
            openLinkImpl?(luxChannelLink)
        case .checkSending:
            let theme = context.sharedContext.currentPresentationData.with { $0 }.theme
            let loading = OverlayStatusController(theme: theme, type: .loading(cancelled: nil))
            presentImpl?(loading)
            let _ = (luxSendingReport(engine: context.engine)
            |> deliverOnMainQueue).startStandalone(next: { [weak loading] report in
                loading?.dismiss()
                presentImpl?(luxAlert(context: context, text: luxSendingText(strings, report)))
            })
        case .checkUpdate:
            openLinkImpl?(luxUpdatesLink)
        case .place:
            let settings = LuxSettingsStore.shared.current
            var initial: CLLocationCoordinate2D?
            if settings.otherLatitude != 0.0 || settings.otherLongitude != 0.0 {
                initial = CLLocationCoordinate2D(latitude: settings.otherLatitude, longitude: settings.otherLongitude)
            }
            pushImpl?(LocationPickerController(context: context, mode: .pick, initialLocation: initial, completion: { location, _, _, _, _ in
                update({ settings in
                    var settings = settings
                    settings.otherLatitude = location.latitude
                    settings.otherLongitude = location.longitude
                    return settings
                })
            }))
        case .share:
            luxShareSettings(context: context, data: LuxSettingsStore.shared.exportedData(), name: "LuxGram-settings.json")
        case .shareSealed:
            luxPresentNewPassword(
                context: context,
                title: luxString(strings, en: "Password for the copy", ru: "Пароль для копии"),
                text: luxString(strings, en: "The settings can be restored only with it. If you forget it, the file is of no use.", ru: "Восстановить настройки можно будет только с ним. Если забудешь пароль, файл уже не открыть."),
                present: { controller in
                    presentImpl?(controller)
                },
                completion: { password in
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = LuxSettingsStore.shared.exportedData(password: password)
                        DispatchQueue.main.async {
                            luxShareSettings(context: context, data: data, name: "LuxGram-copy.json")
                        }
                    }
                }
            )
        case .restore:
            let theme = context.sharedContext.currentPresentationData.with { $0 }.theme
            presentImpl?(legacyICloudFilePicker(theme: theme, mode: .import, documentTypes: ["public.json", "public.text", "public.data"], completion: { urls in
                guard let url = urls.first else {
                    return
                }
                let style = LuxSettingsStore.shared.current.style
                let restored: () -> Void = {
                    let newStyle = LuxSettingsStore.shared.current.style
                    if newStyle != style {
                        luxApplyStyle(context: context, index: Int(newStyle))
                    }
                    presentImpl?(luxAlert(context: context, text: luxString(strings, en: "The settings are restored.", ru: "Настройки восстановлены.")))
                }
                let data = try? Data(contentsOf: url)
                if let data, LuxSettingsStore.isSealed(data) {
                    presentImpl?(luxPasswordController(
                        context: context,
                        title: luxString(strings, en: "Password of the copy", ru: "Пароль копии"),
                        text: "",
                        actionTitle: luxString(strings, en: "Restore", ru: "Восстановить"),
                        check: { password, finish in
                            DispatchQueue.global(qos: .userInitiated).async {
                                let isRestored = LuxSettingsStore.shared.restore(from: data, password: password)
                                DispatchQueue.main.async {
                                    if isRestored {
                                        finish(nil)
                                        restored()
                                    } else {
                                        finish(luxString(strings, en: "Wrong password, or the file is damaged.", ru: "Неверный пароль, или файл повреждён."))
                                    }
                                }
                            }
                        }
                    ))
                } else if let data, LuxSettingsStore.shared.restore(from: data) {
                    restored()
                } else {
                    presentImpl?(luxAlert(context: context, text: luxString(strings, en: "This is not a file with LuxGram settings.", ru: "Это не файл с настройками LuxGram.")))
                }
            }))
        case .reset:
            presentImpl?(textAlertController(context: context, title: luxString(strings, en: "Reset the settings?", ru: "Сбросить настройки?"), text: luxString(strings, en: "All settings of LuxGram return to how they were after installation.", ru: "Все настройки LuxGram вернутся к виду после установки."), actions: [
                TextAlertAction(type: .genericAction, title: strings.Common_Cancel, action: {}),
                TextAlertAction(type: .destructiveAction, title: luxString(strings, en: "Reset", ru: "Сбросить"), action: {
                    let style = LuxSettingsStore.shared.current.style
                    update({ _ in LuxSettings() })
                    if style != 0 {
                        luxApplyStyle(context: context, index: 0)
                    }
                })
            ]))
        }
    }

    let arguments = LuxArguments(open: { page in
        pushImpl?(luxPageController(context: context, page: page))
    }, update: update, run: run)

    let hidesArchive: Signal<Bool, NoError> = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Configuration.ApplicationSpecificPreference(key: ApplicationSpecificPreferencesKeys.chatArchiveSettings))
    |> map { view -> Bool in
        let settings: ChatArchiveSettings = view?.get(ChatArchiveSettings.self) ?? .default
        return settings.isHiddenByDefault
    }
    |> distinctUntilChanged

    let state: Signal<LuxPageState, NoError> = combineLatest(queue: .mainQueue(),
        LuxSettingsStore.shared.signal,
        hidesArchive,
        highQuality.get(),
        words.get(),
        LuxTabs.offerSignal,
        LuxBadge.isOn(engine: context.engine)
    )
    |> map { settings, hidesArchive, highQuality, words, tabsOffer, badge -> LuxPageState in
        return LuxPageState(settings: settings, hidesArchive: hidesArchive, highQualityPhotos: highQuality, words: words, tabsOffer: tabsOffer, badge: badge)
    }

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        state
    )
    |> deliverOnMainQueue
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let presentationData = presentationData.withUpdated(theme: presentationData.theme.withModalBlocksBackground())
        let strings = presentationData.strings
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(luxPageTitle(page, strings: strings)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: luxPageRows(page, state: state, strings: strings), style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    pushImpl = { [weak controller] c in
        controller?.push(c)
    }
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    openLinkImpl = { [weak controller] link in
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: link, forceExternal: false, presentationData: context.sharedContext.currentPresentationData.with { $0 }, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    return controller
}

private func luxSendingText(_ strings: PresentationStrings, _ report: LuxSendingReport) -> String {
    let answer: (Double?) -> String = { seconds in
        guard let seconds else {
            return luxString(strings, en: "files don't get through", ru: "файлы не проходят")
        }
        let value = String(format: "%.1f", seconds)
        return luxString(strings, en: "works, \(value) s", ru: "работает, \(value) с")
    }
    let newName = luxString(strings, en: "New network module", ru: "Новый сетевой модуль")
    let oldName = luxString(strings, en: "Previous network module", ru: "Прежний сетевой модуль")
    var lines: [String] = []
    lines.append((report.currentIsNew ? newName : oldName) + ": " + answer(report.current))
    if report.hasOther {
        lines.append(oldName + ": " + answer(report.other))
        if report.current == nil && report.other != nil {
            lines.append(luxString(strings, en: "Turn on “The previous connection module” and open LuxGram again.", ru: "Включи «Прежний сетевой модуль» и открой LuxGram заново."))
        }
    }
    lines.append(luxString(strings, en: "Messages waiting: \(report.waitingCount)", ru: "Ждут отправки: \(report.waitingCount)"))
    let events = LuxSendLog.events.suffix(8)
    if !events.isEmpty {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        lines.append("")
        for event in events {
            lines.append(formatter.string(from: event.date) + " " + luxString(strings, en: event.en, ru: event.ru))
        }
    }
    return lines.joined(separator: "\n")
}

private func luxAlert(context: AccountContext, text: String) -> ViewController {
    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    return textAlertController(context: context, title: nil, text: text, actions: [
        TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})
    ])
}

/// The settings as a file for the share sheet of the system.
private func luxShareSettings(context: AccountContext, data: Data?, name: String) {
    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
    guard let data else {
        return
    }
    do {
        try data.write(to: url, options: .atomic)
    } catch {
        return
    }
    let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    if let view = context.sharedContext.mainWindow?.hostView.containerView {
        controller.popoverPresentationController?.sourceView = view
        controller.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 1.0, width: 1.0, height: 1.0)
    }
    context.sharedContext.applicationBindings.presentNativeController(controller)
}
