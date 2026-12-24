import Foundation
import UIKit
import TelegramCore

/// The outline of a round avatar: a circle, or a square with the corners chosen in the settings of LuxGram.
func luxAvatarPath(_ rect: CGRect) -> CGPath {
    let settings = LuxSettings.current
    if settings.hasRoundAvatars {
        return CGPath(ellipseIn: rect, transform: nil)
    }
    return UIBezierPath(roundedRect: rect, cornerRadius: CGFloat(settings.avatarRadius(side: Double(rect.width)))).cgPath
}

/// The corners of an avatar that Telegram makes round, and of one it gives small corners (a forum).
func luxAvatarRadius(side: CGFloat, isRound: Bool) -> CGFloat {
    let settings = LuxSettings.current
    if settings.hasRoundAvatars {
        return isRound ? side * 0.5 : floor(side * 0.25)
    }
    return CGFloat(settings.avatarRadius(side: Double(side)))
}
