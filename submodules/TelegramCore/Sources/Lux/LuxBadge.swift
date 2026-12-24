import Foundation
import Postbox
import SwiftSignalKit

/// The sign of LuxGram next to the name of those who switched it on. Telegram has no place for it, so they carry an
/// invisible mark at the end of the name and of the bio. Other apps show both the way they were.
public enum LuxBadge {
    private static let mark: [UInt32] = [0x2063, 0x2064, 0x2063]
    private static let nameLimit = 64
    private static let bioLimit = 70
    private static let premiumBioLimit = 140
    private static let peopleKey = "luxgram-people"

    /// Those with the mark in the bio. A contact has the name this user gave, there is no mark in it.
    private static let people = Atomic<Set<Int64>>(value: LuxBadge.storedPeople())

    private static func storedPeople() -> Set<Int64> {
        let stored = UserDefaults.standard.array(forKey: LuxBadge.peopleKey) as? [NSNumber] ?? []
        return Set(stored.map { $0.int64Value })
    }

    private static func isMarked(_ text: String?) -> Bool {
        guard let text else {
            return false
        }
        var found = 0
        for scalar in text.unicodeScalars {
            if scalar.value == LuxBadge.mark[found] {
                found += 1
                if found == LuxBadge.mark.count {
                    return true
                }
            } else {
                found = scalar.value == LuxBadge.mark[0] ? 1 : 0
            }
        }
        return false
    }

    private static func withoutMark(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where !LuxBadge.mark.contains(scalar.value) {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    private static func withMark(_ text: String, limit: Int) -> String {
        let plain = LuxBadge.withoutMark(text)
        if plain.isEmpty || plain.utf16.count + LuxBadge.mark.count > limit {
            return plain
        }
        var scalars = plain.unicodeScalars
        for value in LuxBadge.mark {
            if let scalar = Unicode.Scalar(value) {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    private static func carriesMark(_ user: TelegramUser) -> Bool {
        return LuxBadge.isMarked(user.lastName) || LuxBadge.isMarked(user.firstName)
    }

    public static func isShown(_ peer: Peer) -> Bool {
        guard let user = peer as? TelegramUser, user.botInfo == nil, LuxSettings.current.showBadges else {
            return false
        }
        if LuxBadge.carriesMark(user) {
            return true
        }
        let id = user.id.id._internalGetInt64Value()
        return LuxBadge.people.with { $0.contains(id) }
    }

    public static func isShown(_ peer: EnginePeer) -> Bool {
        if case let .user(user) = peer {
            let value: Peer = user
            return LuxBadge.isShown(value)
        } else {
            return false
        }
    }

    /// The bio of a person has arrived.
    static func learn(peerId: PeerId, about: String?) {
        let id = peerId.id._internalGetInt64Value()
        let isMarked = LuxBadge.isMarked(about)
        let previous = LuxBadge.people.with { $0 }
        if previous.contains(id) == isMarked {
            return
        }
        let updated = LuxBadge.people.modify { people in
            var people = people
            if isMarked {
                people.insert(id)
            } else {
                people.remove(id)
            }
            return people
        }
        UserDefaults.standard.set(updated.map { NSNumber(value: $0) }, forKey: LuxBadge.peopleKey)
    }

    /// Whether this account carries the mark.
    public static func isOn(engine: TelegramEngine) -> Signal<Bool, NoError> {
        return engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: engine.account.peerId))
        |> map { peer -> Bool in
            guard let peer, case let .user(user) = peer else {
                return false
            }
            return LuxBadge.carriesMark(user)
        }
        |> distinctUntilChanged
    }

    /// Puts the mark at the end of the name and of the bio of this account or takes it away. False when Telegram refused.
    public static func turn(engine: TelegramEngine, isOn: Bool) -> Signal<Bool, NoError> {
        let peerId = engine.account.peerId
        return engine.data.get(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.AboutText(id: peerId)
        )
        |> mapToSignal { peer, aboutText -> Signal<Bool, NoError> in
            guard let peer, case let .user(user) = peer else {
                return .single(false)
            }
            var firstName = LuxBadge.withoutMark(user.firstName ?? "")
            var lastName = LuxBadge.withoutMark(user.lastName ?? "")
            if isOn {
                if lastName.isEmpty {
                    firstName = LuxBadge.withMark(firstName, limit: LuxBadge.nameLimit)
                } else {
                    lastName = LuxBadge.withMark(lastName, limit: LuxBadge.nameLimit)
                }
            }
            var about: String?
            if let value = aboutText.knownValue, let bio = value, !bio.isEmpty {
                let limit = user.flags.contains(.isPremium) ? LuxBadge.premiumBioLimit : LuxBadge.bioLimit
                let updated = isOn ? LuxBadge.withMark(bio, limit: limit) : LuxBadge.withoutMark(bio)
                if updated != bio || updated.unicodeScalars.count != bio.unicodeScalars.count {
                    about = updated
                }
            }
            return engine.accountData.updateProfile(firstName: firstName, lastName: lastName, about: about)
            |> map { _ -> Bool in
                return true
            }
            |> `catch` { _ -> Signal<Bool, NoError> in
                return .single(false)
            }
        }
        |> take(1)
    }
}
