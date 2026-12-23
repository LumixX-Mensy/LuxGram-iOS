import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PromptUI

/// Lies over a chat with a password until the password is typed: nothing of the chat is seen or can be touched.
final class LuxChatCoverView: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private let backButton = UIButton(type: .system)

    private let open: () -> Void
    private let back: () -> Void

    init(presentationData: PresentationData, isPreview: Bool, open: @escaping () -> Void, back: @escaping () -> Void) {
        self.open = open
        self.back = back

        super.init(frame: CGRect())

        let strings = presentationData.strings
        let theme = presentationData.theme
        self.backgroundColor = theme.list.plainBackgroundColor.withAlphaComponent(1.0)
        self.accessibilityViewIsModal = true

        self.iconView.image = UIImage(systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 44.0, weight: .regular))
        self.iconView.tintColor = theme.list.itemAccentColor
        self.iconView.contentMode = .center
        self.addSubview(self.iconView)

        self.titleLabel.text = luxString(strings, en: "This chat is closed with a password", ru: "Чат закрыт паролем")
        self.titleLabel.font = Font.semibold(17.0)
        self.titleLabel.textColor = theme.list.itemPrimaryTextColor
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 0
        self.addSubview(self.titleLabel)

        self.openButton.setTitle(luxString(strings, en: "Enter the password", ru: "Ввести пароль"), for: .normal)
        self.openButton.setTitleColor(theme.list.itemCheckColors.foregroundColor, for: .normal)
        self.openButton.titleLabel?.font = Font.semibold(17.0)
        self.openButton.backgroundColor = theme.list.itemCheckColors.fillColor
        self.openButton.layer.cornerRadius = 25.0
        self.openButton.isHidden = isPreview
        self.openButton.addTarget(self, action: #selector(self.openPressed), for: .touchUpInside)
        self.addSubview(self.openButton)

        self.backButton.setImage(UIImage(systemName: "chevron.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20.0, weight: .semibold)), for: .normal)
        self.backButton.tintColor = theme.list.itemAccentColor
        self.backButton.accessibilityLabel = strings.Common_Back
        self.backButton.isHidden = isPreview
        self.backButton.addTarget(self, action: #selector(self.backPressed), for: .touchUpInside)
        self.addSubview(self.backButton)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func openPressed() {
        self.open()
    }

    @objc private func backPressed() {
        self.back()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let width = max(0.0, min(320.0, size.width - 48.0))
        let titleHeight = ceil(self.titleLabel.sizeThatFits(CGSize(width: width, height: 200.0)).height)
        let top = floor(size.height * 0.42) - 60.0
        self.iconView.frame = CGRect(x: floor((size.width - 80.0) / 2.0), y: top, width: 80.0, height: 60.0)
        self.titleLabel.frame = CGRect(x: floor((size.width - width) / 2.0), y: top + 76.0, width: width, height: titleHeight)
        self.openButton.frame = CGRect(x: floor((size.width - width) / 2.0), y: top + 76.0 + titleHeight + 24.0, width: width, height: 50.0)
        self.backButton.frame = CGRect(x: 8.0, y: max(self.safeAreaInsets.top, self.window?.safeAreaInsets.top ?? 0.0) + 2.0, width: 44.0, height: 44.0)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Whatever is under it must not get the touch.
        return super.hitTest(point, with: event) ?? self
    }
}

extension ChatControllerImpl {
    /// Called once, when the view of the chat is there.
    func luxWatchLock() {
        guard let peerId = self.chatLocation.peerId else {
            return
        }
        self.luxLockDisposable = (LuxChatLocks.shared.lockedSignal(peerId)
        |> deliverOnMainQueue).startStrict(next: { [weak self] isLocked in
            self?.luxSetCovered(isLocked)
        })
    }

    private func luxSetCovered(_ isCovered: Bool) {
        if !isCovered {
            if let cover = self.luxCover {
                self.luxCover = nil
                UIView.animate(withDuration: 0.2, animations: {
                    cover.alpha = 0.0
                }, completion: { _ in
                    cover.removeFromSuperview()
                })
            }
            return
        }
        if self.luxCover != nil {
            return
        }
        self.view.endEditing(true)

        var isPreview = false
        if case .standard(.previewing) = self.presentationInterfaceState.mode {
            isPreview = true
        }
        let cover = LuxChatCoverView(presentationData: self.presentationData, isPreview: isPreview, open: { [weak self] in
            self?.luxAskPassword()
        }, back: { [weak self] in
            guard let self else {
                return
            }
            if let navigationController = self.navigationController as? NavigationController, navigationController.viewControllers.count > 1 {
                let _ = navigationController.popViewController(animated: true)
            } else {
                self.dismiss()
            }
        })
        cover.frame = self.view.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.layer.zPosition = 1000.0
        self.view.addSubview(cover)
        self.luxCover = cover

        // A profile or a media list opened from the chat would stay in sight.
        if let navigationController = self.navigationController as? NavigationController, navigationController.topViewController !== self, navigationController.viewControllers.contains(where: { $0 === self }) {
            let _ = navigationController.popToViewController(self, animated: false)
        }
    }

    func luxAskPassword() {
        guard let peerId = self.chatLocation.peerId, self.luxCover != nil else {
            return
        }
        if case .standard(.previewing) = self.presentationInterfaceState.mode {
            return
        }
        let strings = self.presentationData.strings
        self.present(luxPasswordController(
            context: self.context,
            title: luxString(strings, en: "Password of the chat", ru: "Пароль чата"),
            text: "",
            actionTitle: luxString(strings, en: "Open", ru: "Открыть"),
            check: { password, finish in
                luxOpenLockedChat(peerId: peerId, password: password, strings: strings, completion: finish)
            }
        ), in: .window(.root))
    }
}

/// A notification from a chat with a password tells who wrote, not what.
func luxNotifiedMessages(_ messages: [EngineRawMessage], strings: PresentationStrings) -> [EngineRawMessage] {
    guard let peerId = messages.first?.id.peerId, LuxChatLocks.shared.hasPassword(peerId) else {
        return messages
    }
    let text = luxString(strings, en: "New message", ru: "Новое сообщение")
    var result: [EngineRawMessage] = []
    for message in messages {
        result.append(LuxChatLocks.covered(EngineMessage(message), text: text, keepsAuthor: true)._asMessage())
    }
    return result
}
