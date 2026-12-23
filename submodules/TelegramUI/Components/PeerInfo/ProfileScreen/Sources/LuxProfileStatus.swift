import Foundation
import TelegramCore

/// The line under the name, with the number of the peer when the user wants to see it.
func luxProfileStatus(_ text: String, peerId: EnginePeer.Id) -> String {
    guard LuxSettings.current.showId else {
        return text
    }
    let id = "ID \(peerId.id._internalGetInt64Value())"
    return text.isEmpty ? id : "\(text) · \(id)"
}
