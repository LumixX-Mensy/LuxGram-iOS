import Foundation
import UIKit
import SwiftSignalKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ComponentFlow
import AlertComponent
import AlertInputFieldComponent

/// A window that asks for a password. `check` gets what was typed and answers with what is wrong, or with nil: then the window closes.
public func luxPasswordController(
    context: AccountContext,
    title: String,
    text: String,
    actionTitle: String,
    check: @escaping (String, @escaping (String?) -> Void) -> Void
) -> ViewController {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let strings = presentationData.strings

    let inputState = AlertInputFieldComponent.ExternalState()
    let message = ValuePromise<String>(text, ignoreRepeated: true)
    let isChecking = ValuePromise<Bool>(false, ignoreRepeated: true)
    let isFilled: Signal<Bool, NoError> = inputState.valueSignal
    |> map { value -> Bool in
        return !value.isEmpty
    }

    var applyImpl: (() -> Void)?
    let input = AnyComponentWithIdentity<AlertComponentEnvironment>(
        id: "input",
        component: AnyComponent(
            AlertInputFieldComponent(
                context: context,
                initialValue: nil,
                placeholder: luxString(strings, en: "Password", ru: "Пароль"),
                characterLimit: 128,
                isSecureTextEntry: true,
                autocapitalizationType: .none,
                autocorrectionType: .no,
                isInitiallyFocused: true,
                externalState: inputState,
                returnKeyAction: {
                    applyImpl?()
                }
            )
        )
    )
    let content: Signal<[AnyComponentWithIdentity<AlertComponentEnvironment>], NoError> = message.get()
    |> map { text -> [AnyComponentWithIdentity<AlertComponentEnvironment>] in
        var content: [AnyComponentWithIdentity<AlertComponentEnvironment>] = []
        content.append(AnyComponentWithIdentity(id: "title", component: AnyComponent(AlertTitleComponent(title: title))))
        if !text.isEmpty {
            content.append(AnyComponentWithIdentity(id: "text", component: AnyComponent(AlertTextComponent(content: .plain(text)))))
        }
        content.append(input)
        return content
    }
    let actions: [AlertScreen.Action] = [
        .init(title: strings.Common_Cancel),
        .init(title: actionTitle, type: .default, action: {
            applyImpl?()
        }, autoDismiss: false, isEnabled: isFilled, progress: isChecking.get())
    ]

    let controller = AlertScreen(
        configuration: AlertScreen.Configuration(allowInputInset: true),
        contentSignal: content,
        actionsSignal: .single(actions),
        updatedPresentationData: (presentationData, context.sharedContext.presentationData)
    )
    var isBusy = false
    applyImpl = { [weak controller] in
        let value = inputState.value
        if isBusy || value.isEmpty {
            return
        }
        isBusy = true
        isChecking.set(true)
        check(value, { problem in
            isBusy = false
            isChecking.set(false)
            if let problem {
                message.set(problem)
                inputState.animateError()
            } else {
                controller?.dismiss(completion: nil)
            }
        })
    }
    return controller
}

/// Asks for a new password twice: a slip of the finger must not lock anybody out.
public func luxPresentNewPassword(
    context: AccountContext,
    title: String,
    text: String,
    present: @escaping (ViewController) -> Void,
    completion: @escaping (String) -> Void
) {
    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    present(luxPasswordController(
        context: context,
        title: title,
        text: text,
        actionTitle: luxString(strings, en: "Next", ru: "Дальше"),
        check: { first, finish in
            if first.count < 4 {
                finish(luxString(strings, en: "At least four characters.", ru: "Нужно хотя бы четыре символа."))
                return
            }
            finish(nil)
            present(luxPasswordController(
                context: context,
                title: luxString(strings, en: "Once more", ru: "Ещё раз"),
                text: luxString(strings, en: "Type the same password again.", ru: "Введи тот же пароль ещё раз."),
                actionTitle: strings.Common_Done,
                check: { second, finish in
                    if second == first {
                        finish(nil)
                        completion(first)
                    } else {
                        finish(luxString(strings, en: "The passwords are different. Try once more.", ru: "Пароли не совпали. Попробуй ещё раз."))
                    }
                }
            ))
        }
    ))
}

/// Tries to open a chat with a password. The answer comes on the main thread, nil when the chat is open.
public func luxOpenLockedChat(peerId: EnginePeer.Id, password: String, strings: PresentationStrings, completion: @escaping (String?) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
        let answer = LuxChatLocks.shared.open(peerId, password: password)
        DispatchQueue.main.async {
            switch answer {
            case .opened:
                completion(nil)
            case let .wrong(left):
                completion(luxString(strings, en: "Wrong password. Tries before a pause: \(left).", ru: "Неверный пароль. Попыток до паузы: \(left)."))
            case let .wait(seconds):
                let time = seconds < 60 ? luxString(strings, en: "\(seconds) s", ru: "\(seconds) сек.") : luxString(strings, en: "\((seconds + 59) / 60) min", ru: "\((seconds + 59) / 60) мин.")
                completion(luxString(strings, en: "Too many wrong tries. Wait \(time)", ru: "Слишком много неверных попыток. Подожди \(time)"))
            }
        }
    }
}
