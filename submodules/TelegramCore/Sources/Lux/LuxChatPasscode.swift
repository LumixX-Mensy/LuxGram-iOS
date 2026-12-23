import Foundation
import CommonCrypto

public struct LuxChatPasscode {
    private static func hash(_ passcode: String) -> String {
        let data = Data(passcode.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { bytes in
            _ = CC_SHA256(bytes.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func set(passcode: String, for peerId: Int64) {
        let hashed = hash(passcode)
        LuxSettingsStore.shared.update { settings in
            var settings = settings
            settings.chatPasscodes[String(peerId)] = hashed
            return settings
        }
    }

    public static func remove(for peerId: Int64) {
        LuxSettingsStore.shared.update { settings in
            var settings = settings
            settings.chatPasscodes.removeValue(forKey: String(peerId))
            return settings
        }
    }

    public static func verify(_ passcode: String, for peerId: Int64) -> Bool {
        guard let stored = LuxSettings.current.chatPasscodes[String(peerId)] else {
            return true
        }
        return hash(passcode) == stored
    }

    public static func isLocked(_ peerId: Int64) -> Bool {
        return LuxSettings.current.chatPasscodes[String(peerId)] != nil
    }

    private static var unlockedChats: Set<Int64> = []

    public static func unlock(_ peerId: Int64) {
        unlockedChats.insert(peerId)
    }

    public static func lock(_ peerId: Int64) {
        unlockedChats.remove(peerId)
    }

    public static func isUnlocked(_ peerId: Int64) -> Bool {
        return !isLocked(peerId) || unlockedChats.contains(peerId)
    }

    public static func lockAll() {
        unlockedChats.removeAll()
    }
}
