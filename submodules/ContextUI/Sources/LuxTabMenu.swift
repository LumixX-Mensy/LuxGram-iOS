import Foundation
import UIKit
import Display
import AppBundle
import TelegramCore
import TelegramPresentationData

/// What LuxGram adds to the menu of every tab at the bottom: the editor of the tabs.
public func luxTabMenuItems(strings: PresentationStrings, tab: LuxTab) -> [ContextMenuItem] {
    var items: [ContextMenuItem] = []
    items.append(.separator)
    items.append(.action(ContextMenuActionItem(text: luxString(strings, en: "Set Up Tabs", ru: "Настроить вкладки"), icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/ReorderItems"), color: theme.contextMenu.primaryColor)
    }, action: { c, _ in
        c?.dismiss(completion: {
            LuxTabs.requests.putNext(.edit)
        })
    })))
    return items
}
