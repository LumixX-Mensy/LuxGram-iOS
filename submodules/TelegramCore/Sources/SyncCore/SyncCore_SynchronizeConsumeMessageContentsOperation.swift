import Foundation
import Postbox

public final class SynchronizeConsumeMessageContentsOperation: PostboxCoding {
    public let messageIds: [MessageId]
    /// The user burned the media by hand or by a setting: the sender is told in LuxGram's ghost mode too.
    public let luxBurn: Bool
    
    public init(messageIds: [MessageId], luxBurn: Bool = false) {
        self.messageIds = messageIds
        self.luxBurn = luxBurn
    }
    
    public init(decoder: PostboxDecoder) {
        self.messageIds = MessageId.decodeArrayFromBuffer(decoder.decodeBytesForKeyNoCopy("i")!)
        self.luxBurn = decoder.decodeInt32ForKey("lb", orElse: 0) != 0
    }
    
    public func encode(_ encoder: PostboxEncoder) {
        let buffer = WriteBuffer()
        MessageId.encodeArrayToBuffer(self.messageIds, buffer: buffer)
        encoder.encodeBytes(buffer, forKey: "i")
        encoder.encodeInt32(self.luxBurn ? 1 : 0, forKey: "lb")
    }
}
