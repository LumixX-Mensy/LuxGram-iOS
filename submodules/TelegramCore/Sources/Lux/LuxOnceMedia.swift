import Foundation
import Postbox
import SwiftSignalKit

// Photos, videos and voice messages that disappear after one view or after a few seconds. LuxGram keeps them on this
// device. The sender learns that one was opened only when the user burns it, by hand or with the setting for that; the
// media stays here even then, faded and with a mark. Secret chats keep their own timers.

private func luxHasOwnMedia(_ media: [Media]) -> Bool {
    for item in media {
        if item is TelegramMediaImage || item is TelegramMediaFile {
            return true
        }
    }
    return false
}

private func luxNow() -> Int32 {
    return Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
}

public extension Message {
    /// Whether the message has a view timer and its media is still here.
    var luxHasOnceMedia: Bool {
        if self.id.namespace != Namespaces.Message.Cloud || self.id.peerId.namespace == Namespaces.Peer.SecretChat {
            return false
        }
        if self.autoclearAttribute == nil {
            return false
        }
        return luxHasOwnMedia(self.media)
    }

    /// Whether the media stays here, whatever happens to it on the server.
    var luxKeepsOnceMedia: Bool {
        return LuxSettings.current.keepOnce && self.luxHasOnceMedia
    }

    var luxCanBurn: Bool {
        return self.luxKeepsOnceMedia && self.flags.contains(.Incoming)
    }

    /// The photo library takes photos and usual videos.
    var luxCanSaveOnceMedia: Bool {
        if !self.luxHasOnceMedia {
            return false
        }
        for item in self.media {
            if item is TelegramMediaImage {
                return true
            }
            if let file = item as? TelegramMediaFile {
                return file.isVideo && !file.isInstantVideo
            }
        }
        return false
    }

    /// The file that has to be here before the sender is told.
    var luxOnceResourceId: EngineMediaResource.Id? {
        return luxOnceResource(self).flatMap { EngineMediaResource.Id($0.resource.id) }
    }
}

private func luxOnceResource(_ message: Message) -> (media: Media, resource: TelegramMediaResource, type: MediaResourceUserContentType)? {
    for item in message.media {
        if let image = item as? TelegramMediaImage {
            if let representation = largestImageRepresentation(image.representations) {
                return (image, representation.resource, .image)
            }
        } else if let file = item as? TelegramMediaFile {
            return (file, file.resource, MediaResourceUserContentType(file: file))
        }
    }
    return nil
}

/// The attributes of a message whose media burned: no timer any more, and the mark.
private func luxBurntAttributes(_ attributes: [MessageAttribute], mark: MessageAttribute) -> [MessageAttribute] {
    var result = attributes
    result.removeAll(where: { $0 is AutoclearTimeoutMessageAttribute || $0 is LuxBurntMessageAttribute })
    result.append(mark)
    return result
}

/// The sender or another device of the user knows that the message was opened: its media stays here with a mark and is
/// an ordinary photo or video of the chat from now on.
func luxMarkBurnt(transaction: Transaction, id: MessageId) {
    let mark = LuxBurntMessageAttribute(date: luxNow())
    transaction.updateMessage(id, update: { currentMessage in
        let attributes = luxBurntAttributes(currentMessage.attributes, mark: mark)
        let tags = tagsForStoreMessage(incoming: currentMessage.flags.contains(.Incoming), attributes: attributes, media: currentMessage.media, textEntities: currentMessage.textEntitiesAttribute?.entities, isPinned: false).0
        return .update(StoreMessage(updating: currentMessage, attributes: attributes, tags: currentMessage.tags.union(tags)))
    })
}

/// Whether a newer copy of a stored message may have lost the media, so that the stored one has to be looked at.
func luxMayLoseOnceMedia(attributes: [MessageAttribute], media: [Media]) -> Bool {
    if media.contains(where: { $0 is TelegramMediaExpiredContent }) {
        return LuxSettings.current.keepOnce
    }
    return attributes.contains(where: { $0 is AutoclearTimeoutMessageAttribute })
}

/// What to store in place of the server's copy of a message whose media burned: the media stored here, with the mark.
/// Nil when the server's copy is fine as it is.
func luxVersionWithOnceMedia(previousAttributes: [MessageAttribute], previousMedia: [Media], attributes: [MessageAttribute], media: [Media], tags: MessageTags, incoming: Bool) -> (attributes: [MessageAttribute], media: [Media], tags: MessageTags)? {
    let burnt = previousAttributes.first(where: { $0 is LuxBurntMessageAttribute })
    let isEmptied = media.contains(where: { $0 is TelegramMediaExpiredContent })
    var keptMedia = media
    if isEmptied {
        let hadTimer = previousAttributes.contains(where: { $0 is AutoclearTimeoutMessageAttribute })
        if (burnt == nil && !hadTimer) || !luxHasOwnMedia(previousMedia) {
            return nil
        }
        keptMedia = previousMedia
    } else if burnt == nil {
        return nil
    }
    let keptAttributes = luxBurntAttributes(attributes, mark: burnt ?? LuxBurntMessageAttribute(date: luxNow()))
    let entities = (attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities
    let keptTags = tagsForStoreMessage(incoming: incoming, attributes: keptAttributes, media: keptMedia, textEntities: entities, isPinned: false).0
    return (keptAttributes, keptMedia, tags.union(keptTags))
}

/// Tells the sender that the message was opened. The server deletes the media then, so the file has to be here before.
/// Gives false when there was nothing to burn or the file could not be downloaded.
func _internal_luxBurnOnceMedia(account: Account, messageId: MessageId) -> Signal<Bool, NoError> {
    return account.postbox.transaction { transaction -> Message? in
        guard let message = transaction.getMessage(messageId), message.luxCanBurn else {
            return nil
        }
        return message
    }
    |> mapToSignal { message -> Signal<Bool, NoError> in
        guard let message = message else {
            return .single(false)
        }
        return luxFetchOnceMedia(account: account, message: message)
        |> mapToSignal { isHere -> Signal<Bool, NoError> in
            if !isHere {
                return .single(false)
            }
            return account.postbox.transaction { transaction -> Bool in
                guard let current = transaction.getMessage(messageId), current.luxCanBurn else {
                    return false
                }
                addSynchronizeConsumeMessageContentsOperation(transaction: transaction, messageIds: [messageId], luxBurn: true)
                luxMarkBurnt(transaction: transaction, id: messageId)
                return true
            }
        }
    }
}

private func luxFetchOnceMedia(account: Account, message: Message) -> Signal<Bool, NoError> {
    guard let (media, resource, type) = luxOnceResource(message) else {
        return .single(false)
    }
    let mediaBox = account.postbox.mediaBox
    if mediaBox.completedResourcePath(resource) != nil {
        return .single(true)
    }
    let reference = AnyMediaReference.message(message: MessageReference(message), media: media).resourceReference(resource)
    let fetch = fetchedMediaResource(mediaBox: mediaBox, userLocation: .peer(message.id.peerId), userContentType: type, reference: reference)
    let result: Signal<Bool, NoError> = Signal { subscriber in
        let fetchDisposable = fetch.start(error: { _ in
            subscriber.putNext(false)
            subscriber.putCompletion()
        })
        let dataDisposable = mediaBox.resourceData(resource).start(next: { data in
            if data.complete {
                subscriber.putNext(true)
                subscriber.putCompletion()
            }
        })
        return ActionDisposable {
            fetchDisposable.dispose()
            dataDisposable.dispose()
        }
    }
    return result |> take(1)
}
