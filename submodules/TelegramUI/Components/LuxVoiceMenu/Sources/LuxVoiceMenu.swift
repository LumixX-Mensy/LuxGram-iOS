import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import ContextUI
import AppBundle

/// The chat that records a voice message.
public protocol LuxVoiceHost: AnyObject {
    /// Says the voice message that is being recorded or shown before sending with another voice. `completion` gets false
    /// if the message has to keep the voice it has.
    func luxChangeVoice(_ voice: Int32, completion: @escaping (Bool) -> Void)
}

/// The picture of a voice.
public func luxVoiceIconName(_ voice: Int32) -> String {
    let names = ["Own", "Child", "Girl", "Man", "Rough", "Demon"]
    let index = Int(voice)
    return "Chat/LuxVoice/\(names.indices.contains(index) ? names[index] : names[0])"
}

/// The picture on the button. A mask while the user speaks with the own voice.
public func luxVoiceButtonIconName(_ voice: Int32) -> String {
    return voice == 0 ? "Chat/LuxVoice/Mask" : luxVoiceIconName(voice)
}

private final class LuxVoiceMenuSource: ContextReferenceContentSource {
    private weak var sourceView: UIView?

    /// Choosing a voice leaves the keyboard as it is.
    var forceDisplayBelowKeyboard: Bool {
        return true
    }

    init(sourceView: UIView) {
        self.sourceView = sourceView
    }

    func transitionInfo() -> ContextControllerReferenceViewInfo? {
        guard let sourceView = self.sourceView else {
            return nil
        }
        return ContextControllerReferenceViewInfo(referenceView: sourceView, contentAreaInScreenSpace: mainWindowScreenBounds, actionsPosition: .top)
    }
}

/// The voices over the button that opened them.
public func luxVoiceMenu(presentationData: PresentationData, sourceView: UIView, selected: Int32, action: @escaping (Int32) -> Void) -> ViewController {
    var items: [ContextMenuItem] = []
    for voice in luxVoices {
        let isSelected = voice == selected
        items.append(.action(ContextMenuActionItem(text: luxVoiceName(voice, strings: presentationData.strings), icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: luxVoiceIconName(voice)), color: theme.contextMenu.primaryColor)
        }, additionalLeftIcon: { theme in
            return isSelected ? generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Check"), color: theme.contextMenu.primaryColor) : UIImage()
        }, iconPosition: .left, action: { _, f in
            f(.default)
            action(voice)
        }, accessibilityIsSelected: isSelected)))
    }
    return makeContextController(
        presentationData: presentationData,
        source: .reference(LuxVoiceMenuSource(sourceView: sourceView)),
        items: .single(ContextController.Items(content: .list(items))),
        gesture: nil
    )
}
