import Foundation
import Postbox
import SwiftSignalKit

/// Messages with the words from the user's own list are not shown.
public enum LuxFilters {
    private struct Compiled {
        let words: [String]
        let ignoresCase: Bool
        let expressions: [NSRegularExpression]
    }

    private static let compiled = Atomic<Compiled?>(value: nil)

    /// The expressions are made once and stay until the list changes. A line that is no valid expression is taken as
    /// plain text.
    private static func expressions(_ settings: LuxSettings) -> [NSRegularExpression] {
        if let current = LuxFilters.compiled.with({ $0 }), current.words == settings.filters, current.ignoresCase == settings.filtersIgnoreCase {
            return current.expressions
        }
        let options: NSRegularExpression.Options = settings.filtersIgnoreCase ? [.caseInsensitive] : []
        var expressions: [NSRegularExpression] = []
        for word in settings.filters {
            if let expression = try? NSRegularExpression(pattern: word, options: options) {
                expressions.append(expression)
            } else if let expression = try? NSRegularExpression(pattern: NSRegularExpression.escapedPattern(for: word), options: options) {
                expressions.append(expression)
            }
        }
        let updated = Compiled(words: settings.filters, ignoresCase: settings.filtersIgnoreCase, expressions: expressions)
        let _ = LuxFilters.compiled.swap(updated)
        return expressions
    }

    private static func matches(_ message: Message, expressions: [NSRegularExpression], inChats: Bool) -> Bool {
        guard message.flags.contains(.Incoming), !message.text.isEmpty else {
            return false
        }
        if !inChats {
            guard let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info else {
                return false
            }
        }
        let range = NSRange(location: 0, length: (message.text as NSString).length)
        return expressions.contains(where: { $0.firstMatch(in: message.text, options: [], range: range) != nil })
    }

    /// Which of these messages are hidden. An album goes as a whole.
    public static func hidden(_ messages: [Message]) -> Set<MessageId> {
        let settings = LuxSettings.current
        guard settings.filtersOn, !settings.filters.isEmpty else {
            return Set()
        }
        let expressions = LuxFilters.expressions(settings)
        var ids = Set<MessageId>()
        var groups = Set<Int64>()
        for message in messages where LuxFilters.matches(message, expressions: expressions, inChats: settings.filtersInChats) {
            ids.insert(message.id)
            if let groupingKey = message.groupingKey {
                groups.insert(groupingKey)
            }
        }
        if !groups.isEmpty {
            for message in messages {
                if let groupingKey = message.groupingKey, groups.contains(groupingKey) {
                    ids.insert(message.id)
                }
            }
        }
        return ids
    }

    /// The hidden messages right after a read one are read with it: nobody will ever see them on the screen.
    public static func readIndex(_ index: MessageIndex, messages: [Message]) -> MessageIndex {
        let hidden = LuxFilters.hidden(messages)
        if hidden.isEmpty {
            return index
        }
        var result = index
        for message in messages where message.index > index {
            if !hidden.contains(message.id) {
                break
            }
            result = message.index
        }
        return result
    }
}
