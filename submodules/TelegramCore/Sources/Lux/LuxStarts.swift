import Foundation

/// When LuxGram was started before: a start the user does not remember was somebody else's.
public enum LuxStarts {
    private static let currentKey = "luxgram-start"
    private static let previousKey = "luxgram-start-before"

    public static func record() {
        LuxRecordings.clean()
        let defaults = UserDefaults.standard
        if let last = defaults.object(forKey: LuxStarts.currentKey) as? Date {
            defaults.set(last, forKey: LuxStarts.previousKey)
        }
        defaults.set(Date(), forKey: LuxStarts.currentKey)
    }

    public static var previous: Date? {
        return UserDefaults.standard.object(forKey: LuxStarts.previousKey) as? Date
    }
}
