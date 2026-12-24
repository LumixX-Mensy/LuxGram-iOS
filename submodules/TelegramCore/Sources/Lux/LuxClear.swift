import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi
import MtProtoKit

// Empties a group, a channel or a discussion for everybody, as if it had just been created. Telegram itself does it at
// once only for the owner of a chat that is not too large; the rest goes here in parts. Only messages are deleted:
// nothing in this file leaves a chat, deletes it or changes who owns it.

public extension TelegramChannel {
    /// Whether the user may delete the messages of others here.
    var luxCanClearForEveryone: Bool {
        if self.isMonoForum {
            return false
        }
        guard case .member = self.participationStatus else {
            return false
        }
        return self.hasPermission(.deleteAllMessages)
    }
}

public extension TelegramGroup {
    var luxCanClearForEveryone: Bool {
        guard case .Member = self.membership else {
            return false
        }
        switch self.role {
        case .creator:
            return true
        case let .admin(rights, _):
            return rights.rights.contains(.canDeleteMessages)
        case .member:
            return false
        }
    }
}

public extension EnginePeer {
    var luxCanClearForEveryone: Bool {
        switch self {
        case let .channel(channel):
            return channel.luxCanClearForEveryone
        case let .legacyGroup(group):
            return group.luxCanClearForEveryone
        default:
            return false
        }
    }
}

private struct LuxClearState {
    var offsetId: Int32 = 0
    var pass: Int = 0
    var deleted: Int = 0
}

private struct LuxClearPage {
    var isEmpty: Bool = true
    var lowestId: Int32 = Int32.max
    var messageIds: [Int32] = []
    var topicIds: [Int32] = []
}

private func luxClearPage(_ result: Api.messages.Messages) -> LuxClearPage? {
    let apiMessages: [Api.Message]
    switch result {
    case let .messages(messagesData):
        apiMessages = messagesData.messages
    case let .messagesSlice(messagesSliceData):
        apiMessages = messagesSliceData.messages
    case let .channelMessages(channelMessagesData):
        apiMessages = channelMessagesData.messages
    case .messagesNotModified:
        return nil
    }
    var page = LuxClearPage()
    page.isEmpty = apiMessages.isEmpty
    for message in apiMessages {
        let id: Int32
        switch message {
        case let .message(messageData):
            id = messageData.id
            page.messageIds.append(id)
        case let .messageService(messageServiceData):
            id = messageServiceData.id
            switch messageServiceData.action {
            case .messageActionTopicCreate:
                page.topicIds.append(id)
            case .messageActionChannelCreate, .messageActionChannelMigrateFrom, .messageActionChatMigrateTo, .messageActionHistoryClear:
                // The line that a chat begins with: Telegram never deletes it.
                break
            default:
                page.messageIds.append(id)
            }
        case let .messageEmpty(messageEmptyData):
            id = messageEmptyData.id
        }
        page.lowestId = min(page.lowestId, id)
    }
    return page
}

/// How many were deleted, nil when it makes no sense to go on.
private func luxDeleteMessages(network: Network, stateManager: AccountStateManager, peer: Peer, ids: [Int32]) -> Signal<Int?, NoError> {
    if ids.isEmpty {
        return .single(0)
    }
    let request: Signal<Api.messages.AffectedMessages, MTRpcError>
    let isChannel = peer.id.namespace == Namespaces.Peer.CloudChannel
    if isChannel {
        guard let inputChannel = apiInputChannel(peer) else {
            return .single(nil)
        }
        request = network.request(Api.functions.channels.deleteMessages(channel: inputChannel, id: ids))
    } else {
        request = network.request(Api.functions.messages.deleteMessages(flags: 1 << 0, id: ids))
    }
    // -1: refused, -2: any other error.
    let answer: Signal<Int, NoError> = request
    |> map { result -> Int in
        switch result {
        case let .affectedMessages(affectedMessagesData):
            let (pts, ptsCount) = (affectedMessagesData.pts, affectedMessagesData.ptsCount)
            if isChannel {
                stateManager.addUpdateGroups([.updateChannelPts(channelId: peer.id.id._internalGetInt64Value(), pts: pts, ptsCount: ptsCount)])
            } else {
                stateManager.addUpdateGroups([.updatePts(pts: pts, ptsCount: ptsCount)])
            }
        }
        return ids.count
    }
    |> `catch` { error -> Signal<Int, NoError> in
        let text: String = error.errorDescription ?? ""
        if text.contains("DELETE_FORBIDDEN") || text == "MESSAGE_ID_INVALID" || text == "MSG_ID_INVALID" {
            return .single(-1)
        }
        return .single(-2)
    }
    return answer
    |> mapToSignal { count -> Signal<Int?, NoError> in
        if count >= 0 {
            return .single(count)
        }
        if count == -2 {
            return .single(nil)
        }
        if ids.count == 1 {
            return .single(0)
        }
        // One of them can't be deleted, the others can.
        let half = ids.count / 2
        let first = Array(ids[0 ..< half])
        let second = Array(ids[half ..< ids.count])
        return luxDeleteMessages(network: network, stateManager: stateManager, peer: peer, ids: first)
        |> mapToSignal { firstCount -> Signal<Int?, NoError> in
            guard let firstCount else {
                return .single(nil)
            }
            return luxDeleteMessages(network: network, stateManager: stateManager, peer: peer, ids: second)
            |> map { secondCount -> Int? in
                return secondCount.flatMap { firstCount + $0 }
            }
        }
    }
}

/// A topic goes together with the line it begins with.
private func luxDeleteTopic(network: Network, stateManager: AccountStateManager, peer: Peer, inputPeer: Api.InputPeer, id: Int32) -> Signal<Void, NoError> {
    let step: Signal<Void, Bool> = network.request(Api.functions.messages.deleteTopicHistory(peer: inputPeer, topMsgId: id))
    |> map { result -> Int32 in
        switch result {
        case let .affectedHistory(affectedHistoryData):
            stateManager.addUpdateGroups([.updateChannelPts(channelId: peer.id.id._internalGetInt64Value(), pts: affectedHistoryData.pts, ptsCount: affectedHistoryData.ptsCount)])
            return affectedHistoryData.offset
        }
    }
    |> `catch` { _ -> Signal<Int32, Bool> in
        return .single(0)
    }
    |> mapToSignal { offset -> Signal<Void, Bool> in
        return offset > 0 ? .complete() : .fail(true)
    }
    return (step |> restart)
    |> `catch` { _ -> Signal<Void, NoError> in
        return .complete()
    }
}

/// Marks the choosing of messages that stay, it uses the page where messages are chosen for a report.
public let luxExceptionsOption = Data("lux.exceptions".utf8)

/// Deletes everything in a chat for everybody except `messageIds`. Gives how many were deleted so far.
public func luxClearExcept(account: Account, peerId: PeerId, messageIds: [MessageId]) -> Signal<Int, NoError> {
    let postbox = account.postbox
    let network = account.network
    let stateManager: AccountStateManager = account.stateManager
    let kept = Set(messageIds)
    return postbox.transaction { transaction -> ([Peer], Set<Int32>) in
        var peers: [Peer] = []
        if let peer = transaction.getPeer(peerId) {
            peers.append(peer)
        }
        // The group it was before.
        if let cachedData = transaction.getPeerCachedData(peerId: peerId) as? CachedChannelData, let reference = cachedData.migrationReference, let peer = transaction.getPeer(reference.maxMessageId.peerId) {
            peers.append(peer)
        }
        var topics = Set<Int32>()
        for id in kept {
            if let threadId = transaction.getMessage(id)?.threadId {
                topics.insert(Int32(clamping: threadId))
            }
        }
        return (peers, topics)
    }
    |> mapToSignal { peers, topics -> Signal<Int, NoError> in
        let total = Atomic<Int>(value: 0)
        var result: Signal<Int, NoError> = .complete()
        for peer in peers {
            let keep = Set(kept.filter { $0.peerId == peer.id && $0.namespace == Namespaces.Message.Cloud }.map { $0.id })
            let part = Signal<Int, NoError> { subscriber in
                return luxClearForEveryone(network: network, stateManager: stateManager, peer: peer, keep: keep, keepTopics: topics, removed: { ids, topicIds in
                    return postbox.transaction { transaction -> Void in
                        _internal_deleteMessages(transaction: transaction, mediaBox: postbox.mediaBox, ids: (ids + topicIds).map { MessageId(peerId: peer.id, namespace: Namespaces.Message.Cloud, id: $0) })
                        for id in topicIds {
                            transaction.setMessageHistoryThreadInfo(peerId: peer.id, threadId: Int64(id), info: nil)
                        }
                    }
                    |> afterNext { _ in
                        subscriber.putNext(total.modify { $0 + ids.count })
                    }
                }).start(completed: {
                    subscriber.putCompletion()
                })
            }
            // What others had deleted before and only this phone still has.
            let forgetting = postbox.transaction { transaction -> Void in
                var ids: [MessageId] = []
                transaction.withAllMessages(peerId: peer.id, namespace: Namespaces.Message.Cloud, { message in
                    if message.luxDeletedDate != nil && !kept.contains(message.id) {
                        ids.append(message.id)
                    }
                    return true
                })
                if !ids.isEmpty {
                    _internal_deleteMessages(transaction: transaction, mediaBox: postbox.mediaBox, ids: ids)
                }
            }
            |> mapToSignal { _ -> Signal<Int, NoError> in
                return .complete()
            }
            result = result
            |> then(part)
            |> then(forgetting)
        }
        return result
    }
}

/// Deletes page after page until only the first line of the chat and what is in `keep` is left. Does nothing without the
/// right to delete. `removed` is told what is gone after every page.
func luxClearForEveryone(network: Network, stateManager: AccountStateManager, peer: Peer, keep: Set<Int32> = [], keepTopics: Set<Int32> = [], removed: (([Int32], [Int32]) -> Signal<Void, NoError>)? = nil) -> Signal<Void, NoError> {
    let isAllowed: Bool
    if let channel = peer as? TelegramChannel {
        isAllowed = channel.luxCanClearForEveryone
    } else if let group = peer as? TelegramGroup {
        // The part from before the group became a supergroup has no members any more.
        if case .creator = group.role {
            isAllowed = true
        } else {
            isAllowed = group.luxCanClearForEveryone
        }
    } else {
        isAllowed = false
    }
    guard isAllowed, let inputPeer = apiInputPeer(peer) else {
        return .complete()
    }
    let state = Atomic<LuxClearState>(value: LuxClearState())
    let step: Signal<Void, Bool> = deferred { () -> Signal<Void, Bool> in
        let offsetId: Int32 = state.with { $0.offsetId }
        return network.request(Api.functions.messages.getHistory(peer: inputPeer, offsetId: offsetId, offsetDate: 0, addOffset: 0, limit: 100, maxId: 0, minId: 0, hash: 0))
        |> map { result -> LuxClearPage? in
            return luxClearPage(result)
        }
        |> `catch` { _ -> Signal<LuxClearPage?, Bool> in
            return .single(nil)
        }
        |> mapToSignal { page -> Signal<Void, Bool> in
            guard var page else {
                return .fail(true)
            }
            page.messageIds.removeAll(where: { keep.contains($0) })
            page.topicIds.removeAll(where: { keepTopics.contains($0) || keep.contains($0) })
            let lowestId = page.lowestId
            let messageIds = page.messageIds
            let topicIds = page.topicIds
            if page.isEmpty {
                // Something could be written meanwhile.
                let again: Bool = state.with { $0.offsetId != 0 && $0.deleted > 0 && $0.pass < 2 }
                if !again {
                    return .fail(true)
                }
                let _ = state.modify { current in
                    return LuxClearState(offsetId: 0, pass: current.pass + 1, deleted: 0)
                }
                return .complete()
            }
            return luxDeleteMessages(network: network, stateManager: stateManager, peer: peer, ids: messageIds)
            |> castError(Bool.self)
            |> mapToSignal { count -> Signal<Void, Bool> in
                guard let count else {
                    return .fail(true)
                }
                if count == 0 && !messageIds.isEmpty && topicIds.isEmpty {
                    return .fail(true)
                }
                let _ = state.modify { current in
                    return LuxClearState(offsetId: lowestId, pass: current.pass, deleted: current.deleted + count)
                }
                var topics: Signal<Void, NoError> = .complete()
                for id in topicIds {
                    topics = topics
                    |> then(luxDeleteTopic(network: network, stateManager: stateManager, peer: peer, inputPeer: inputPeer, id: id))
                }
                // One that Telegram did not let go stays on this phone too, until the chat is loaded again.
                if let removed, count == messageIds.count {
                    topics = topics
                    |> then(removed(messageIds, topicIds)
                    |> mapToSignal { _ -> Signal<Void, NoError> in
                        return .complete()
                    })
                }
                return topics
                |> castError(Bool.self)
            }
        }
    }
    return (step |> restart)
    |> `catch` { _ -> Signal<Void, NoError> in
        return .complete()
    }
}
