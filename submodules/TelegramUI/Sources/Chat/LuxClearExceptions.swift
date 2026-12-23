import Foundation
import UIKit
import SwiftSignalKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatPresentationInterfaceState
import OverlayStatusController
import PresentationDataUtils
import UndoUI

/// "Clear, Except…": the messages that stay are marked in the chat, everything else is deleted for everybody.
extension ChatControllerImpl {
    func luxChooseExceptions() {
        let title = luxString(self.presentationData.strings, en: "Exceptions", ru: "Исключения")
        self.beginReportSelection(reason: NavigateToChatControllerParams.ReportReason(title: title, option: luxExceptionsOption, message: nil))
    }

    func luxClear(except messageIds: Set<EngineMessage.Id>) {
        guard let peerId = self.chatLocation.peerId, !messageIds.isEmpty else {
            return
        }
        let strings = self.presentationData.strings
        let title = luxString(strings, en: "Clear for everyone?", ru: "Очистить у всех?")
        let text = luxString(
            strings,
            en: "All other messages will be deleted for everyone. They can't be brought back.\n\nExceptions: \(messageIds.count). They will not be deleted.",
            ru: "Все остальные сообщения удалятся у всех. Вернуть их нельзя.\n\nИсключения: \(messageIds.count). Они не удалятся."
        )
        let alertController = textAlertController(
            context: self.context,
            title: title,
            text: text,
            actions: [
                TextAlertAction(type: .genericAction, title: strings.Common_Cancel, action: {}),
                TextAlertAction(type: .destructiveAction, title: luxString(strings, en: "Clear", ru: "Очистить"), action: { [weak self] in
                    self?.luxStartClearing(peerId: peerId, messageIds: messageIds)
                })
            ]
        )
        self.present(alertController, in: .window(.root))
    }

    private func luxStartClearing(peerId: EnginePeer.Id, messageIds: Set<EngineMessage.Id>) {
        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { state in
            return state.updatedReportReason(nil).updatedInterfaceState { $0.withoutSelectionState() }
        })

        let disposable = MetaDisposable()
        let statusController = OverlayStatusController(theme: self.presentationData.theme, type: .loading(cancelled: {
            disposable.dispose()
        }))
        self.present(statusController, in: .window(.root))

        let strings = self.presentationData.strings
        let count = messageIds.count
        disposable.set((luxClearExcept(account: self.context.account, peerId: peerId, messageIds: Array(messageIds))
        |> deliverOnMainQueue).start(completed: { [weak self, weak statusController] in
            statusController?.dismiss()
            guard let self else {
                return
            }
            let text = luxString(strings, en: "Cleared for everyone, exceptions: \(count)", ru: "Очищено у всех, исключения остались: \(count)")
            self.present(UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), in: .current)
        }))
    }
}
