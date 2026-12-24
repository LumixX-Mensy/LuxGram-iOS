import Foundation
import Postbox
import SwiftSignalKit

/// Passwords of single chats. A chat with one is covered until the password is typed, and again as soon as the app goes to
/// the background. They stay on this phone: they are not in the file with the settings and a reset does not touch them.
public final class LuxChatLocks {
    public static let shared = LuxChatLocks()

    public enum Answer: Equatable {
        case opened
        /// How many tries are left before a pause.
        case wrong(Int)
        /// Seconds to wait.
        case wait(Int)
    }

    private struct Lock: Codable, Equatable {
        var salt: Data
        var hash: Data
        var rounds: Int
        var misses: Int
        var closedUntil: Double
    }

    private struct State: Equatable {
        var locks: [String: Lock]
        var opened: Set<String>
    }

    private static let key = "luxgram-chat-locks"
    private static let tries = 5

    private let defaults: UserDefaults
    private let state: Atomic<State>
    private let promise: ValuePromise<State>

    private init() {
        self.defaults = LuxSettingsStore.sharedDefaults()
        var locks: [String: Lock] = [:]
        if let data = self.defaults.data(forKey: LuxChatLocks.key), let stored = try? JSONDecoder().decode([String: Lock].self, from: data) {
            locks = stored
        }
        let state = State(locks: locks, opened: Set())
        self.state = Atomic(value: state)
        self.promise = ValuePromise(state, ignoreRepeated: true)
    }

    private static func name(_ peerId: PeerId) -> String {
        return String(peerId.toInt64())
    }

    private func change(_ f: (inout State) -> Void) {
        let changed = self.state.modify { state in
            var state = state
            f(&state)
            return state
        }
        if let data = try? JSONEncoder().encode(changed.locks) {
            self.defaults.set(data, forKey: LuxChatLocks.key)
        }
        self.promise.set(changed)
    }

    public func hasPassword(_ peerId: PeerId) -> Bool {
        return self.state.with { !$0.locks.isEmpty && $0.locks[LuxChatLocks.name(peerId)] != nil }
    }

    /// A copy for the places where the chat is only mentioned: when it came and whether it is read stay, what is in it does not.
    public static func covered(_ message: EngineMessage, text: String, keepsAuthor: Bool = false) -> EngineMessage {
        var result = message._asMessage()
            .withUpdatedText(text)
            .withUpdatedMedia([])
            .withUpdatedAttributes([])
            .withUpdatedForwardInfo(nil)
        if !keepsAuthor {
            result = result.withUpdatedAuthor(nil)
        }
        // Lists compare messages by it.
        return EngineMessage(result.withUpdatedStableVersion(stableVersion: result.stableVersion &+ 1_000_000_000))
    }

    /// There is a password, and it has not been typed since the app was opened.
    public func isLocked(_ peerId: PeerId) -> Bool {
        let name = LuxChatLocks.name(peerId)
        return self.state.with { $0.locks[name] != nil && !$0.opened.contains(name) }
    }

    public func lockedSignal(_ peerId: PeerId) -> Signal<Bool, NoError> {
        let name = LuxChatLocks.name(peerId)
        return self.promise.get()
        |> map { state -> Bool in
            return state.locks[name] != nil && !state.opened.contains(name)
        }
        |> distinctUntilChanged
    }

    /// Which chats have a password: the list of chats shows no messages of them.
    public var protectedChats: Signal<Set<String>, NoError> {
        return self.promise.get()
        |> map { state -> Set<String> in
            return Set(state.locks.keys)
        }
        |> distinctUntilChanged
    }

    public func setPassword(_ password: String, for peerId: PeerId) -> Bool {
        guard let salt = LuxSecret.random(LuxSecret.saltLength), let hash = LuxSecret.derive(password, salt: salt, rounds: LuxSecret.rounds) else {
            return false
        }
        let name = LuxChatLocks.name(peerId)
        self.change { state in
            state.locks[name] = Lock(salt: salt, hash: hash, rounds: LuxSecret.rounds, misses: 0, closedUntil: 0.0)
            state.opened.remove(name)
        }
        return true
    }

    public func removePassword(for peerId: PeerId) {
        let name = LuxChatLocks.name(peerId)
        self.change { state in
            state.locks.removeValue(forKey: name)
            state.opened.remove(name)
        }
    }

    /// Takes a noticeable moment, so not on the main thread.
    public func open(_ peerId: PeerId, password: String) -> Answer {
        let name = LuxChatLocks.name(peerId)
        guard let lock = self.state.with({ $0.locks[name] }) else {
            return .opened
        }
        let now = Date().timeIntervalSince1970
        // A clock that was turned back must not close the chat for years.
        if lock.closedUntil > now && lock.closedUntil < now + 3600.0 {
            return .wait(Int((lock.closedUntil - now).rounded(.up)))
        }
        if let hash = LuxSecret.derive(password, salt: lock.salt, rounds: lock.rounds), LuxSecret.isEqual(hash, lock.hash) {
            self.change { state in
                state.locks[name]?.misses = 0
                state.locks[name]?.closedUntil = 0.0
                state.opened.insert(name)
            }
            return .opened
        }
        let misses = lock.misses + 1
        // The first pause is half a minute, every following one twice as long, up to half an hour.
        var pause = 0.0
        if misses >= LuxChatLocks.tries {
            pause = min(1800.0, 30.0 * pow(2.0, Double(min(10, misses - LuxChatLocks.tries))))
        }
        self.change { state in
            state.locks[name]?.misses = misses
            state.locks[name]?.closedUntil = pause > 0.0 ? now + pause : 0.0
        }
        return pause > 0.0 ? .wait(Int(pause)) : .wrong(LuxChatLocks.tries - misses)
    }

    public func lockAll() {
        if self.state.with({ $0.opened.isEmpty }) {
            return
        }
        self.change { state in
            state.opened.removeAll()
        }
    }
}
