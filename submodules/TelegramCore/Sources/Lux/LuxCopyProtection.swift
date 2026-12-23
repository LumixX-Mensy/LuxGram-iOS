import Foundation
import Postbox

public extension CachedUserData {
    /// Whether saving and forwarding is off in this private chat, by either side. LuxGram ignores it when the user
    /// allowed copying everywhere.
    var luxForbidsCopying: Bool {
        if LuxSettings.current.allowCopying {
            return false
        }
        return self.flags.contains(.copyProtectionEnabled) || self.flags.contains(.myCopyProtectionEnabled)
    }
}

/// Whether a forward of `message` has to go out as a new message: the server no longer has it or its media, or LuxGram allows
/// copying and the server would refuse the forward because the chat or the author forbade it.
func luxForwardsAsCopy(transaction: Transaction, message: Message) -> Bool {
    if message.luxDeletedDate != nil || message.luxBurntDate != nil {
        return true
    }
    guard LuxSettings.current.allowCopying else {
        return false
    }
    if message.isCopyProtectedOnServer() {
        return true
    }
    if message.id.peerId.namespace == Namespaces.Peer.CloudUser, let cachedData = transaction.getPeerCachedData(peerId: message.id.peerId) as? CachedUserData {
        return cachedData.flags.contains(.copyProtectionEnabled) || cachedData.flags.contains(.myCopyProtectionEnabled)
    }
    return false
}

/// The text of a copy with its author's name as the first line, in bold. The mark "Forwarded from" belongs to real
/// forwards, so a copy says it in words.
func luxCopiedText(message: Message, text: String, attributes: [MessageAttribute]) -> (text: String, attributes: [MessageAttribute]) {
    guard let name = luxAuthorName(message), !name.isEmpty else {
        return (text, attributes)
    }
    let nameLength = (name as NSString).length
    let shift = nameLength + (text.isEmpty ? 0 : 1)
    var entities: [MessageTextEntity] = [MessageTextEntity(range: 0 ..< nameLength, type: .Bold)]
    var result: [MessageAttribute] = []
    for attribute in attributes {
        if let attribute = attribute as? TextEntitiesMessageAttribute {
            for entity in attribute.entities {
                entities.append(MessageTextEntity(range: (entity.range.lowerBound + shift) ..< (entity.range.upperBound + shift), type: entity.type))
            }
        } else {
            result.append(attribute)
        }
    }
    result.append(TextEntitiesMessageAttribute(entities: entities))
    return (text.isEmpty ? name : "\(name)\n\(text)", result)
}

/// Who wrote the message first: the source of a forwarded one, else its author, else the chat it stands in.
private func luxAuthorName(_ message: Message) -> String? {
    if let forwardInfo = message.forwardInfo {
        return forwardInfo.author?.debugDisplayTitle ?? forwardInfo.authorSignature
    }
    return (message.author ?? message.peers[message.id.peerId])?.debugDisplayTitle
}

/// The media of a protected message as a new file of the user's own: the server refuses the original's reference
/// outside its chat. A file that is not wholly on the device keeps its reference, and a map, a contact or a link
/// preview needs no upload.
func luxMediaForCopy(mediaBox: MediaBox, media: Media) -> Media {
    func localCopy(_ resource: TelegramMediaResource) -> LocalFileMediaResource? {
        guard let path = mediaBox.completedResourcePath(resource) else {
            return nil
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber
        let copy = LocalFileMediaResource(fileId: Int64.random(in: Int64.min ... Int64.max), size: size?.int64Value)
        mediaBox.copyResourceData(from: resource.id, to: copy.id, synchronous: true)
        return copy
    }

    if let image = media as? TelegramMediaImage {
        // The largest size that is here: the preview alone is a few hundred pixels wide.
        let representations = image.representations.sorted(by: { Int64($0.dimensions.width) * Int64($0.dimensions.height) > Int64($1.dimensions.width) * Int64($1.dimensions.height) })
        for representation in representations {
            if let resource = localCopy(representation.resource) {
                let updated = TelegramMediaImageRepresentation(dimensions: representation.dimensions, resource: resource, progressiveSizes: [], immediateThumbnailData: nil)
                return TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.LocalImage, id: resource.fileId), representations: [updated], immediateThumbnailData: image.immediateThumbnailData, reference: nil, partialReference: nil, flags: [])
            }
        }
        return image
    }
    if let file = media as? TelegramMediaFile {
        guard let resource = localCopy(file.resource) else {
            return file
        }
        return TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: resource.fileId), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: file.immediateThumbnailData, mimeType: file.mimeType, size: resource.size, attributes: file.attributes, alternativeRepresentations: [])
    }
    return media
}
