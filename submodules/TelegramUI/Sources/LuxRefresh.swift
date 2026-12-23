import Foundation
import UIKit
import BackgroundTasks
import UserNotifications
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import LocalizedPeerData
import AccountContext
import AppLock

/// New messages for a closed LuxGram without the notifications of Apple, which only an app of a paid developer account
/// gets. From time to time iOS lets the app look for something new, and what has come is announced by the phone itself.
/// When that is, iOS decides: mostly from the hours in which LuxGram is opened.
final class LuxRefresh {
    /// iOS may take any later time, but not an earlier one.
    private static let pause: Double = 5.0 * 60.0
    /// iOS gives about thirty seconds.
    private static let longest: Double = 22.0
    private static let mark = "lux_message_"

    private let context: Signal<SharedApplicationContext, NoError>
    private let identifier: String?
    private let accountsDisposable = MetaDisposable()
    private var messageDisposables: [AccountRecordId: Disposable] = [:]
    /// Notifications come from Apple then, and a second one of our own would be too much.
    private var hasAddress: Bool {
        return LuxAddress.isAccepted
    }

    init(context: Signal<SharedApplicationContext, NoError>) {
        self.context = context
        // Whoever signs the app may have changed its name, what it is allowed to ask for stays as it was written.
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        self.identifier = permitted?.first(where: { $0.hasSuffix(".refresh") })

        self.accountsDisposable.set((context
        |> take(1)
        |> mapToSignal { context in
            return context.sharedContext.activeAccountContexts
        }
        |> deliverOnMainQueue).start(next: { [weak self] _, accounts, _ in
            self?.update(accounts.map({ $0.1 }))
        }))
    }

    deinit {
        self.accountsDisposable.dispose()
        for (_, disposable) in self.messageDisposables {
            disposable.dispose()
        }
    }

    // MARK: - The time iOS gives

    /// Has to be called before the app has finished launching.
    func register() {
        guard let identifier = self.identifier else {
            return
        }
        let _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: DispatchQueue.main, launchHandler: { [weak self] task in
            guard let self else {
                task.setTaskCompleted(success: false)
                return
            }
            self.run(task)
        })
    }

    func schedule() {
        guard let identifier = self.identifier, LuxSettings.current.watch, !self.hasAddress else {
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: LuxRefresh.pause)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch let error {
            Logger.shared.log("LuxRefresh", "not planned: \(error)")
        }
    }

    private func run(_ task: BGTask) {
        self.schedule()

        let disposable = MetaDisposable()
        var isDone = false
        let finish: (Bool) -> Void = { success in
            if !isDone {
                isDone = true
                disposable.dispose()
                task.setTaskCompleted(success: success)
            }
        }
        task.expirationHandler = {
            DispatchQueue.main.async {
                finish(false)
            }
        }
        disposable.set((self.context
        |> take(1)
        |> mapToSignal { context -> Signal<Never, NoError> in
            return context.sharedContext.activeAccountContexts
            |> take(1)
            |> deliverOnMainQueue
            |> mapToSignal { _, accounts, _ -> Signal<Never, NoError> in
                let polls = accounts.map { _, account, _ -> Signal<Bool, NoError> in
                    context.notificationManager.beginPollingState(account: account.account)
                    return context.notificationManager.isPollingState(accountId: account.account.id)
                    |> filter { !$0 }
                    |> take(1)
                }
                if polls.isEmpty {
                    return .complete()
                }
                return combineLatest(queue: .mainQueue(), polls)
                |> take(1)
                |> ignoreValues
            }
        }
        |> timeout(LuxRefresh.longest, queue: .mainQueue(), alternate: .complete())
        // What has come is put on the screen a moment after it is in the chats.
        |> then(Signal<Never, NoError>.complete() |> delay(1.5, queue: .mainQueue()))
        |> deliverOnMainQueue).start(completed: {
            finish(true)
        }))
    }

    // MARK: - The messages

    private func update(_ accounts: [AccountContext]) {
        let ids = Set(accounts.map({ $0.account.id }))
        for id in Array(self.messageDisposables.keys) where !ids.contains(id) {
            self.messageDisposables.removeValue(forKey: id)?.dispose()
        }
        for account in accounts where self.messageDisposables[account.account.id] == nil {
            self.messageDisposables[account.account.id] = (account.account.stateManager.notificationMessages
            |> deliverOnMainQueue).start(next: { [weak self, weak account] list in
                guard let self, let account, UIApplication.shared.applicationState == .background, LuxSettings.current.watch, !self.hasAddress else {
                    return
                }
                for (messages, _, notify, _) in list where notify {
                    for message in messages {
                        self.show(EngineMessage(message), account: account)
                    }
                }
            })
        }
    }

    private func show(_ message: EngineMessage, account: AccountContext) {
        guard message.flags.contains(.Incoming), let peer = message.peers[message.id.peerId].flatMap({ EnginePeer($0) }) else {
            return
        }
        let isMuted = message.attributes.contains(where: { attribute in
            if let attribute = attribute as? NotificationInfoMessageAttribute {
                return attribute.flags.contains(.muted)
            } else {
                return false
            }
        })
        let messageId = message.id
        let accountId = account.account.id
        let sharedContext = account.sharedContext
        let presentationData = sharedContext.currentPresentationData.with { $0 }
        let strings = presentationData.strings

        let content = UNMutableNotificationContent()
        content.title = peer.displayTitle(strings: strings, displayOrder: presentationData.nameDisplayOrder)
        var text = foldLineBreaks(descriptionStringForMessage(contentSettings: account.currentContentSettings.with { $0 }, message: message, strings: strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: account.account.peerId).0.string)
        if let author = message.author, author.id != peer.id {
            text = author.compactDisplayTitle + ": " + text
        }
        content.body = String(text.prefix(300))
        content.threadIdentifier = "\(messageId.peerId.toInt64())"
        // The names that a tap on a notification is read by.
        content.userInfo = [
            "accountId": accountId.int64,
            "peerId": messageId.peerId.toInt64()
        ]
        if !isMuted {
            content.sound = .default
        }

        // With a passcode nobody learns from the screen what is behind it.
        let isLocked = (sharedContext.appLockContext as? AppLockContextImpl)?.isCurrentlyLocked ?? .single(false)
        let _ = (combineLatest(queue: .mainQueue(), isLocked |> take(1), account.engine.data.get(TelegramEngine.EngineData.Item.NotificationSettings.Global()))
        |> take(1)
        |> deliverOnMainQueue).start(next: { isLocked, settings in
            let previews: Bool
            switch peer {
            case .user, .secretChat:
                previews = settings.privateChats.displayPreviews
            case .legacyGroup, .community:
                previews = settings.groupChats.displayPreviews
            case let .channel(channel):
                if case .broadcast = channel.info {
                    previews = settings.channels.displayPreviews
                } else {
                    previews = settings.groupChats.displayPreviews
                }
            }
            if isLocked {
                content.title = "LuxGram"
            }
            if isLocked || !previews || LuxChatLocks.shared.hasPassword(messageId.peerId) || messageId.peerId.namespace == Namespaces.Peer.SecretChat {
                content.body = luxString(strings, en: "New message", ru: "Новое сообщение")
            }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "\(LuxRefresh.mark)\(accountId.int64)_\(messageId.peerId.toInt64())_\(messageId.id)", content: content, trigger: nil), withCompletionHandler: nil)
        })
    }

    /// LuxGram is open, everything is in the chats.
    func clear() {
        let center = UNUserNotificationCenter.current()
        center.getDeliveredNotifications(completionHandler: { notifications in
            let identifiers = notifications.map({ $0.request.identifier }).filter({ $0.hasPrefix(LuxRefresh.mark) })
            if !identifiers.isEmpty {
                center.removeDeliveredNotifications(withIdentifiers: identifiers)
            }
        })
    }
}
