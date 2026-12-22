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

/// What LuxGram changes in the menu of a message: the history of its edits and the items the user hid.
func luxContextMenuItems(_ items: [ContextMenuItem], context: AccountContext, message: EngineRawMessage, presentationData: PresentationData, controllerInteraction: ChatControllerInteraction) -> [ContextMenuItem] {
    var result = items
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
