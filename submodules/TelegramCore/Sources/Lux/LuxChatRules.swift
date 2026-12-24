import Foundation
import Postbox

/// The ghost mode of one chat goes before the common one. Being online is told to everybody at once, so it has no part here.
extension LuxSettings {
    public static let chatHidesRead: Int32 = 1
    public static let chatHidesTyping: Int32 = 4
    public static let chatHidesStories: Int32 = 8
    public static let chatHidesAll: Int32 = LuxSettings.chatHidesRead | LuxSettings.chatHidesTyping | LuxSettings.chatHidesStories

    /// What is chosen for this chat, nil while it follows the common settings.
    public func ghost(in peerId: PeerId) -> Int32? {
        return self.chatGhost[String(peerId.toInt64())]
    }

    public func withGhost(_ value: Int32?, in peerId: PeerId) -> LuxSettings {
        var result = self
        result.chatGhost[String(peerId.toInt64())] = value
        return result
    }

    public func hidesRead(in peerId: PeerId?) -> Bool {
        guard let peerId, let own = self.ghost(in: peerId) else {
            return self.hideRead
        }
        return own & LuxSettings.chatHidesRead != 0
    }

    public func hidesTyping(in peerId: PeerId) -> Bool {
        guard let own = self.ghost(in: peerId) else {
            return self.hideTyping
        }
        return own & LuxSettings.chatHidesTyping != 0
    }

    public func hidesStories(of peerId: PeerId) -> Bool {
        guard let own = self.ghost(in: peerId) else {
            return self.hideStories
        }
        return own & LuxSettings.chatHidesStories != 0
    }

    /// Where the app says the user is, nil for the real place.
    public var otherCoordinate: (latitude: Double, longitude: Double)? {
        guard self.otherPlace, abs(self.otherLatitude) <= 90.0, abs(self.otherLongitude) <= 180.0, self.otherLatitude != 0.0 || self.otherLongitude != 0.0 else {
            return nil
        }
        return (self.otherLatitude, self.otherLongitude)
    }

    /// Whether a message to this chat goes without a sound on the other side.
    public func sendsSilently(to peerId: PeerId) -> Bool {
        guard self.silent == 1, let own = self.ghost(in: peerId) else {
            return self.sendsSilently
        }
        return own != 0
    }
}
