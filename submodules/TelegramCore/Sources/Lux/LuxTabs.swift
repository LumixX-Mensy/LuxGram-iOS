import Foundation
import SwiftSignalKit

/// The tabs at the bottom of the main screen, in the order Telegram has them.
public enum LuxTab: String, CaseIterable {
    case contacts
    case calls
    case news
    case chats
    case settings

    /// Nothing else leads to these two.
    public var isFixed: Bool {
        return self == .chats || self == .settings
    }
}

public struct LuxTabState: Equatable {
    public let tab: LuxTab
    public let isShown: Bool

    public init(tab: LuxTab, isShown: Bool) {
        self.tab = tab
        self.isShown = isShown
    }
}

/// What Telegram would show while the user has chosen nothing.
public struct LuxTabsOffer: Equatable {
    public let calls: Bool
    /// Not every account has news.
    public let news: Bool

    public init(calls: Bool, news: Bool) {
        self.calls = calls
        self.news = news
    }
}

public enum LuxTabsRequest {
    case edit
    case hidden(LuxTab)
}

/// Which tabs are there and in what order. `LuxSettings.tabs` keeps their names, a hidden one has a minus in front.
public enum LuxTabs {
    /// From the menu of a tab to the main screen.
    public static let requests = ValuePipe<LuxTabsRequest>()

    private static let offerValue = Atomic<LuxTabsOffer>(value: LuxTabsOffer(calls: false, news: false))
    private static let offerPromise = ValuePromise<LuxTabsOffer>(LuxTabsOffer(calls: false, news: false), ignoreRepeated: true)

    public static var offer: LuxTabsOffer {
        return LuxTabs.offerValue.with { $0 }
    }

    public static var offerSignal: Signal<LuxTabsOffer, NoError> {
        return LuxTabs.offerPromise.get()
    }

    public static func setOffer(_ offer: LuxTabsOffer) {
        let _ = LuxTabs.offerValue.swap(offer)
        LuxTabs.offerPromise.set(offer)
    }

    /// Every tab this account can have, the hidden ones too.
    public static func available(_ stored: [String], offer: LuxTabsOffer) -> [LuxTabState] {
        return LuxTabs.all(stored, offer: offer).filter { state in
            return state.tab != .news || offer.news
        }
    }

    /// Those on the screen, from left to right.
    public static func shown() -> [LuxTab] {
        let states = LuxTabs.available(LuxSettings.current.tabs, offer: LuxTabs.offer)
        return states.filter { $0.isShown }.map { $0.tab }
    }

    private static func all(_ stored: [String], offer: LuxTabsOffer) -> [LuxTabState] {
        var result: [LuxTabState] = []
        for word in stored {
            let isHidden = word.hasPrefix("-")
            guard let tab = LuxTab(rawValue: isHidden ? String(word.dropFirst()) : word) else {
                continue
            }
            if result.contains(where: { $0.tab == tab }) {
                continue
            }
            result.append(LuxTabState(tab: tab, isShown: !isHidden || tab.isFixed))
        }
        let isChosen = !result.isEmpty
        for tab in LuxTab.allCases {
            if result.contains(where: { $0.tab == tab }) {
                continue
            }
            let isShown: Bool
            switch tab {
            case .chats, .settings:
                isShown = true
            case .contacts:
                isShown = !isChosen && !offer.news
            case .calls:
                isShown = !isChosen && offer.calls
            case .news:
                isShown = !isChosen && offer.news
            }
            result.append(LuxTabState(tab: tab, isShown: isShown))
        }
        return result
    }

    private static func store(_ states: [LuxTabState]) {
        let words = states.map { state -> String in
            return state.isShown ? state.tab.rawValue : "-" + state.tab.rawValue
        }
        LuxSettingsStore.shared.update({ settings in
            var settings = settings
            settings.tabs = words
            return settings
        })
    }

    /// The tabs of `shown()` in another order. The hidden ones keep their places.
    public static func setOrder(_ tabs: [LuxTab]) {
        let offer = LuxTabs.offer
        guard Set(tabs) == Set(LuxTabs.shown()) else {
            return
        }
        var index = 0
        var states: [LuxTabState] = []
        for state in LuxTabs.all(LuxSettings.current.tabs, offer: offer) {
            if state.isShown && (state.tab != .news || offer.news) && index < tabs.count {
                states.append(LuxTabState(tab: tabs[index], isShown: true))
                index += 1
            } else {
                states.append(state)
            }
        }
        LuxTabs.store(states)
    }

    public static func turn(_ tab: LuxTab, _ isShown: Bool) {
        if tab.isFixed {
            return
        }
        LuxTabs.store(LuxTabs.all(LuxSettings.current.tabs, offer: LuxTabs.offer).map { state -> LuxTabState in
            return state.tab == tab ? LuxTabState(tab: tab, isShown: isShown) : state
        })
    }

    /// Telegram has a switch of its own for the calls. It keeps working once the tabs are chosen here.
    public static func followCalls(_ isShown: Bool) {
        if !LuxSettings.current.tabs.isEmpty && LuxTabs.shown().contains(.calls) != isShown {
            LuxTabs.turn(.calls, isShown)
        }
    }
}
