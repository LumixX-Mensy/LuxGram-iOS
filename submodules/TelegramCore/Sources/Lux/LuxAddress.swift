import Foundation

/// Whether notifications can come from Apple. An address from Apple is not enough for it: Telegram sends only for an app that has
/// given it a certificate, and refuses the address of any other. What Telegram answered last is kept for the next start.
public enum LuxAddress {
    private static let key = "luxgram-address-accepted"

    public static var isAccepted: Bool {
        return UserDefaults.standard.bool(forKey: LuxAddress.key)
    }

    static func answered(isAccepted: Bool) {
        if LuxAddress.isAccepted != isAccepted {
            UserDefaults.standard.set(isAccepted, forKey: LuxAddress.key)
        }
    }

    /// Apple gives no address at all to an app that is signed with a free Apple ID.
    public static func refused() {
        LuxAddress.answered(isAccepted: false)
    }
}
