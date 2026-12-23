import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

/// Saves a photo or video that disappears after viewing to the photo library.
public func luxSaveOnceMedia(context: AccountContext, message: EngineRawMessage) -> Signal<Float, NoError> {
    guard message.luxCanSaveOnceMedia, let media = message.media.first(where: { $0 is TelegramMediaImage || $0 is TelegramMediaFile }) else {
        return .complete()
    }
    let reference = AnyMediaReference.message(message: MessageReference(message), media: media)
    return saveToCameraRoll(context: context, userLocation: .peer(message.id.peerId), mediaReference: reference)
}

/// Called when the user opens such a photo or video: saves it when the setting for that is on, each one once.
public func luxSaveOpenedOnceMedia(context: AccountContext, message: EngineRawMessage) {
    guard LuxSettings.current.saveOnce, message.luxCanSaveOnceMedia, message.flags.contains(.Incoming) else {
        return
    }
    let defaults = UserDefaults.standard
    let key = "luxgram-saved-once"
    let id = "\(context.account.peerId.toInt64()) \(message.id.peerId.toInt64()) \(message.id.id)"
    var saved = defaults.stringArray(forKey: key) ?? []
    if saved.contains(id) {
        return
    }
    saved.append(id)
    defaults.set(Array(saved.suffix(500)), forKey: key)
    let _ = luxSaveOnceMedia(context: context, message: message).startStandalone()
}
