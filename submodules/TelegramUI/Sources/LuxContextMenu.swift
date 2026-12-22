import Foundation
import UIKit
import TelegramCore
import TelegramPresentationData
import ContextUI
import Display
import AppBundle
import AccountContext
import PresentationDataUtils
import TelegramStringFormatting
import ChatControllerInteraction
import SwiftSignalKit
import SaveToCameraRoll
import UndoUI

/// What LuxGram changes in the menu of a message: burning and saving a photo with a view timer, the history of its edits
/// and the items the user hid.
func luxContextMenuItems(_ items: [ContextMenuItem], context: AccountContext, message: EngineRawMessage, presentationData: PresentationData, controllerInteraction: ChatControllerInteraction) -> [ContextMenuItem] {
    var result = luxOnceMenuItems(context: context, message: message, presentationData: presentationData, controllerInteraction: controllerInteraction)
    if !result.isEmpty && !items.isEmpty {
        result.append(.separator)
    }
    result.append(contentsOf: items)
    let versions = message.luxEditVersions
    if !versions.isEmpty {
        let title = luxString(presentationData.strings, en: "Edit History", ru: "История изменений")
        let item: ContextMenuItem = .action(ContextMenuActionItem(text: title, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Time"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            f(.default)
            let text = versions.reversed().map { version -> String in
                return "\(stringForFullDate(timestamp: version.date, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat))\n\(version.text)"
            }.joined(separator: "\n\n")
            controllerInteraction.presentControllerInCurrent(textAlertController(context: context, title: title, text: text, actions: [
                TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
            ]), nil)
        }))
        // Before the red items and the ones after the last line.
        let index = result.lastIndex(where: { item in
            if case .separator = item {
                return true
            }
            return false
        }) ?? result.endIndex
        result.insert(item, at: index)
    }

    // A message that is not sent yet keeps its whole menu: there is no other way to cancel or repeat it.
    let hidden = Set(LuxSettings.current.hiddenMenuItems)
    guard !hidden.isEmpty, message.id.namespace == Namespaces.Message.Cloud || message.id.peerId.namespace == Namespaces.Peer.SecretChat else {
        return result
    }
    var titles = Set<String>()
    for item in LuxMenuItem.allCases where hidden.contains(item.rawValue) {
        titles.formUnion(item.titles(presentationData.strings))
    }
    result = result.filter { item in
        if case let .action(action) = item {
            return !titles.contains(action.text)
        }
        return true
    }
    return luxWithoutSpareSeparators(result)
}

private func luxOnceMenuItems(context: AccountContext, message: EngineRawMessage, presentationData: PresentationData, controllerInteraction: ChatControllerInteraction) -> [ContextMenuItem] {
    var result: [ContextMenuItem] = []
    let strings = presentationData.strings
    let showText: (String) -> Void = { text in
        controllerInteraction.presentControllerInCurrent(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), nil)
    }
    if message.luxCanBurn {
        let title = luxString(strings, en: "Burn", ru: "Сжечь")
        result.append(.action(ContextMenuActionItem(text: title, icon: { _ in
            return UIImage(systemName: "flame", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19.0, weight: .regular))?.withTintColor(UIColor(rgb: 0xff7a1a), renderingMode: .alwaysOriginal)
        }, action: { _, f in
            f(.default)
            if let resourceId = message.luxOnceResourceId, context.engine.resources.completedResourcePath(id: resourceId) == nil {
                showText(luxString(strings, en: "Downloading it first, so that it stays with you", ru: "Сначала скачиваю, чтобы осталось у тебя"))
            }
            let _ = (context.engine.messages.luxBurnOnceMedia(messageId: message.id)
            |> deliverOnMainQueue).startStandalone(next: { burnt in
                if burnt {
                    showText(luxString(strings, en: "Burned: the sender sees that you opened it. It stays with you.", ru: "Сожжено: отправитель видит, что ты открыл(а). У тебя всё осталось."))
                } else {
                    showText(luxString(strings, en: "It could not be downloaded, so it is not burned", ru: "Не получилось скачать, поэтому не сожжено"))
                }
            })
        })))
    }
    if message.luxCanSaveOnceMedia {
        let title = luxString(strings, en: "Save to Photos", ru: "Сохранить в галерею")
        result.append(.action(ContextMenuActionItem(text: title, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Save"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            f(.default)
            let _ = (luxSaveOnceMedia(context: context, message: message)
            |> deliverOnMainQueue).startStandalone(completed: {
                Queue.mainQueue().after(0.2) {
                    controllerInteraction.presentControllerInCurrent(UndoOverlayController(presentationData: presentationData, content: .mediaSaved(text: luxString(strings, en: "Saved to Photos", ru: "Сохранено в галерею")), elevatedLayout: false, action: { _ in return true }), nil)
                }
            })
        })))
    }
    return result
}

/// The lines of a menu divide something from something: none at its ends, none twice.
private func luxWithoutSpareSeparators(_ items: [ContextMenuItem]) -> [ContextMenuItem] {
    var result: [ContextMenuItem] = []
    var pending: ContextMenuItem?
    for item in items {
        if case .separator = item {
            if !result.isEmpty {
                pending = item
            }
        } else {
            if let separator = pending {
                result.append(separator)
                pending = nil
            }
            result.append(item)
        }
    }
    return result
}
