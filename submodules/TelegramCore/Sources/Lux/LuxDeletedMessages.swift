import Foundation
import Postbox

/// Whether LuxGram keeps `message` when the server removes it: a real message of a chat. Service lines ("joined the
/// group"), scheduled and local copies go as usual.
private func luxKeepsWhenDeleted(_ message: Message) -> Bool {
    if message.id.namespace != Namespaces.Message.Cloud && message.id.namespace != Namespaces.Message.SecretIncoming {
        return false
    }
    for media in message.media {
        if media is TelegramMediaAction {
            return false
        }
    }
    return true
}

/// Marks the stored messages of `ids` as deleted instead of removing them, while LuxGram's setting is on. Returns the
/// ids the caller still has to remove: all of them with the setting off.
///
/// Only for deletions that came from the server. What the user deletes here is removed at once by
/// `_internal_deleteMessagesInteractively`, so it is no longer stored when the server confirms it.
func luxKeepDeletedMessages(transaction: Transaction, ids: [MessageId]) -> [MessageId] {
    guard LuxSettings.current.keepDeleted else {
        return ids
    }
    let date = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    var removed: [MessageId] = []
    for id in ids {
        guard let message = transaction.getMessage(id), luxKeepsWhenDeleted(message) else {
            removed.append(id)
            continue
        }
        // A channel's view asks the server again about every message stamped below the channel's state. Without a
        // fresh stamp it would ask about the kept message each time the chat opens.
        let pts = (transaction.getPeerChatState(id.peerId) as? ChannelState)?.pts
        transaction.updateMessage(id, update: { currentMessage in
            var attributes = currentMessage.attributes
            if !attributes.contains(where: { $0 is LuxDeletedMessageAttribute }) {
                attributes.append(LuxDeletedMessageAttribute(date: date))
            }
            if let pts {
                attributes.removeAll(where: { $0 is ChannelMessageStateVersionAttribute })
                attributes.append(ChannelMessageStateVersionAttribute(pts: pts))
            }
            // Its timer is over: with the attribute left, the timer would come back to this message for ever.
            attributes.removeAll(where: { $0 is AutoremoveTimeoutMessageAttribute || $0 is AutoclearTimeoutMessageAttribute })
            return .update(StoreMessage(updating: currentMessage, attributes: attributes, tags: currentMessage.tags))
        })
    }
    return removed
}

/// The attributes of an edited message with the text it had before, while LuxGram's setting is on. `attributes` are the
/// new copy's own, `previous` is the stored message.
func luxAttributesWithEditHistory(previous: Message, updatedText: String, attributes: [MessageAttribute]) -> [MessageAttribute] {
    guard LuxSettings.current.keepEdits, previous.text != updatedText, !previous.text.isEmpty else {
        return attributes
    }
    let date = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    var result = attributes
    result.removeAll(where: { $0 is LuxEditHistoryMessageAttribute })
    result.append(LuxEditHistoryMessageAttribute(versions: previous.luxEditVersions + [LuxEditHistoryMessageAttribute.Version(date: date, text: previous.text)]))
    return result
}
