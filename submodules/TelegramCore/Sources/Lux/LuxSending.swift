import Foundation
import Postbox
internal import TelegramApi
import SwiftSignalKit

extension LuxSettings {
    /// How many recent stickers are kept, Telegram keeps twenty.
    var recentStickersLimit: Int {
        return self.moreStickers ? 200 : 20
    }
}

/// The same messages, without a sound for the one who gets them when the settings ask for it.
func luxSilentMessages(_ messages: [(Bool, EnqueueMessage)], peerId: PeerId) -> [(Bool, EnqueueMessage)] {
    guard LuxSettings.current.sendsSilently(to: peerId), peerId.namespace != Namespaces.Peer.SecretChat else {
        return messages
    }
    var result: [(Bool, EnqueueMessage)] = []
    for (transformedMedia, message) in messages {
        let updated = message.withUpdatedAttributes { attributes -> [MessageAttribute] in
            if attributes.contains(where: { $0 is NotificationInfoMessageAttribute }) {
                return attributes
            }
            var attributes = attributes
            attributes.append(NotificationInfoMessageAttribute(flags: .muted))
            return attributes
        }
        result.append((transformedMedia, updated))
    }
    return result
}

/// An answer shows that the chat was seen, so the ghost mode tells the server about it then.
func luxReadAfterSending(account: Account, peerId: PeerId) {
    let settings = LuxSettings.current
    guard settings.hidesRead(in: peerId), settings.readAfterSend, peerId.namespace != Namespaces.Peer.SecretChat else {
        return
    }
    guard let stateManager = account.stateManager else {
        return
    }
    let network = account.network
    let signal = account.postbox.transaction { transaction -> (peer: Peer, maxId: Int32)? in
        guard let peer = transaction.getPeer(peerId), let states = transaction.getPeerReadStates(peerId) else {
            return nil
        }
        for (namespace, state) in states where namespace == Namespaces.Message.Cloud {
            if case let .idBased(maxIncomingReadId, _, _, _, _) = state, maxIncomingReadId > 0 {
                return (peer, maxIncomingReadId)
            }
        }
        return nil
    }
    |> mapToSignal { value -> Signal<Void, NoError> in
        guard let value else {
            return .complete()
        }
        if let inputChannel = apiInputChannel(value.peer) {
            return network.request(Api.functions.channels.readHistory(channel: inputChannel, maxId: value.maxId))
            |> map(Optional.init)
            |> `catch` { _ -> Signal<Api.Bool?, NoError> in
                return .single(nil)
            }
            |> mapToSignal { _ -> Signal<Void, NoError> in
                return .complete()
            }
        }
        guard let inputPeer = apiInputPeer(value.peer) else {
            return .complete()
        }
        return network.request(Api.functions.messages.readHistory(peer: inputPeer, maxId: value.maxId))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.messages.AffectedMessages?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { result -> Signal<Void, NoError> in
            if case let .affectedMessages(data)? = result {
                stateManager.addUpdateGroups([.updatePts(pts: data.pts, ptsCount: data.ptsCount)])
            }
            return .complete()
        }
    }
    let _ = signal.startStandalone()
}
