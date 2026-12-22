import Foundation
import Postbox

/// The server removed this message and LuxGram kept it. `date` is when that was noticed.
public final class LuxDeletedMessageAttribute: MessageAttribute {
    public let date: Int32

    public init(date: Int32) {
        self.date = date
    }

    public init(decoder: PostboxDecoder) {
        self.date = decoder.decodeInt32ForKey("d", orElse: 0)
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32(self.date, forKey: "d")
    }
}

/// The texts a message had before it was edited, the oldest first, each with the time it was replaced.
public final class LuxEditHistoryMessageAttribute: MessageAttribute {
    public struct Version: Equatable {
        public let date: Int32
        public let text: String

        public init(date: Int32, text: String) {
            self.date = date
            self.text = text
        }
    }

    /// A message edited more often keeps the latest ones: a bot may edit the same message every second.
    private static let limit = 50

    public let versions: [Version]

    public init(versions: [Version]) {
        self.versions = Array(versions.suffix(LuxEditHistoryMessageAttribute.limit))
    }

    public init(decoder: PostboxDecoder) {
        let dates = decoder.decodeInt32ArrayForKey("d")
        let texts = decoder.decodeStringArrayForKey("t")
        self.versions = zip(dates, texts).map { Version(date: $0.0, text: $0.1) }
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32Array(self.versions.map(\.date), forKey: "d")
        encoder.encodeStringArray(self.versions.map(\.text), forKey: "t")
    }
}

public extension Message {
    /// When the message was removed on the server, nil for one that is still there.
    var luxDeletedDate: Int32? {
        for attribute in self.attributes {
            if let attribute = attribute as? LuxDeletedMessageAttribute {
                return attribute.date
            }
        }
        return nil
    }

    var luxEditVersions: [LuxEditHistoryMessageAttribute.Version] {
        for attribute in self.attributes {
            if let attribute = attribute as? LuxEditHistoryMessageAttribute {
                return attribute.versions
            }
        }
        return []
    }
}
