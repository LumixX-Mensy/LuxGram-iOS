import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AppBundle

func luxTabTitle(_ tab: LuxTab, strings: PresentationStrings) -> String {
    switch tab {
    case .contacts:
        return strings.Contacts_Title
    case .calls:
        return strings.Calls_TabTitle
    case .news:
        return strings.News_Title
    case .chats:
        return strings.DialogList_Title
    case .settings:
        return strings.Settings_Title
    }
}

func luxTabIcon(_ tab: LuxTab) -> UIImage? {
    switch tab {
    case .contacts:
        return UIImage(bundleImageName: "Chat List/Tabs/IconContacts")
    case .calls:
        return UIImage(bundleImageName: "Chat List/Tabs/IconCalls")
    case .news:
        return UIImage(bundleImageName: "Chat List/Tabs/IconNews")
    case .chats:
        return UIImage(bundleImageName: "Chat List/Tabs/IconChats")
    case .settings:
        return UIImage(bundleImageName: "Chat List/Tabs/IconSettings")
    }
}

private let luxTabsBlockHeight: CGFloat = 112.0

/// The bar of the main screen in small. Its tabs are dragged to other places.
final class LuxTabsItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let tabs: [LuxTab]
    let sectionId: ItemListSectionId
    let moved: ([LuxTab]) -> Void

    init(presentationData: ItemListPresentationData, tabs: [LuxTab], sectionId: ItemListSectionId, moved: @escaping ([LuxTab]) -> Void) {
        self.presentationData = presentationData
        self.tabs = tabs
        self.sectionId = sectionId
        self.moved = moved
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = LuxTabsItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

            node.contentSize = layout.contentSize
            node.insets = layout.insets

            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply() })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? LuxTabsItemNode {
                let makeLayout = nodeValue.asyncLayout()

                async {
                    let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                    Queue.mainQueue().async {
                        completion(layout, { _ in
                            apply()
                        })
                    }
                }
            }
        }
    }
}

final class LuxTabsItemNode: LuxBlockItemNode {
    private let contentNode: ASDisplayNode
    private var contentView: LuxTabsView?
    private var item: LuxTabsItem?

    override init() {
        self.contentNode = ASDisplayNode()

        super.init()

        self.insertContent(self.contentNode)
    }

    func asyncLayout() -> (_ item: LuxTabsItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        return { [weak self] item, params, neighbors in
            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: luxTabsBlockHeight), insets: itemListNeighborsGroupedInsets(neighbors, params))
            return (layout, { [weak self] in
                guard let self else {
                    return
                }
                self.item = item
                self.updateBlock(theme: item.presentationData.theme, params: params, neighbors: neighbors, layout: layout)
                self.contentNode.frame = CGRect(origin: CGPoint(), size: layout.contentSize)

                let contentView: LuxTabsView
                if let current = self.contentView {
                    contentView = current
                } else {
                    contentView = LuxTabsView(moved: { [weak self] tabs in
                        self?.item?.moved(tabs)
                    })
                    self.contentView = contentView
                    self.contentNode.view.addSubview(contentView)
                }
                contentView.frame = CGRect(x: params.leftInset, y: 0.0, width: max(1.0, params.width - params.leftInset - params.rightInset), height: luxTabsBlockHeight)
                contentView.update(presentationData: item.presentationData, tabs: item.tabs)
            })
        }
    }
}

private final class LuxTabView: UIView {
    let iconView: UIImageView
    let titleLabel: UILabel

    init(tab: LuxTab) {
        self.iconView = UIImageView()
        self.iconView.image = luxTabIcon(tab)?.withRenderingMode(.alwaysTemplate)
        self.iconView.contentMode = .scaleAspectFit
        self.titleLabel = UILabel()
        self.titleLabel.font = Font.medium(10.0)
        self.titleLabel.textAlignment = .center
        self.titleLabel.adjustsFontSizeToFitWidth = true
        self.titleLabel.minimumScaleFactor = 0.7

        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.addSubview(self.iconView)
        self.addSubview(self.titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateLayout(size: CGSize) {
        self.bounds = CGRect(origin: CGPoint(), size: size)
        self.iconView.frame = CGRect(x: floor((size.width - 30.0) / 2.0), y: 8.0, width: 30.0, height: 30.0)
        self.titleLabel.frame = CGRect(x: 2.0, y: 39.0, width: max(1.0, size.width - 4.0), height: 14.0)
    }
}

private final class LuxTabsView: UIView, UIGestureRecognizerDelegate {
    private let moved: ([LuxTab]) -> Void
    private let barView: UIView
    private var tabViews: [LuxTab: LuxTabView] = [:]
    private var tabs: [LuxTab] = []
    private var draggedTab: LuxTab?
    private var grabOffset: CGFloat = 0.0
    private var tabsBeforeDrag: [LuxTab] = []
    private let feedback = UISelectionFeedbackGenerator()

    init(moved: @escaping ([LuxTab]) -> Void) {
        self.moved = moved
        self.barView = UIView()

        super.init(frame: CGRect())

        self.barView.layer.borderWidth = UIScreenPixel
        self.barView.layer.shadowColor = UIColor.black.cgColor
        self.barView.layer.shadowOpacity = 0.12
        self.barView.layer.shadowRadius = 14.0
        self.barView.layer.shadowOffset = CGSize(width: 0.0, height: 4.0)
        self.barView.disablesInteractiveTransitionGestureRecognizer = true
        self.addSubview(self.barView)

        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(self.panned(_:)))
        recognizer.delegate = self
        self.barView.addGestureRecognizer(recognizer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Up and down the finger scrolls the page.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else {
            return true
        }
        let velocity = recognizer.velocity(in: self.barView)
        return abs(velocity.x) > abs(velocity.y)
    }

    private var slotWidth: CGFloat {
        return (self.barView.bounds.width - 12.0) / CGFloat(max(1, self.tabs.count))
    }

    private func center(at index: Int) -> CGPoint {
        return CGPoint(x: 6.0 + self.slotWidth * (CGFloat(index) + 0.5), y: self.barView.bounds.height / 2.0)
    }

    @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
        let point = recognizer.location(in: self.barView)
        switch recognizer.state {
        case .began:
            let start = point.x - recognizer.translation(in: self.barView).x
            let index = max(0, min(self.tabs.count - 1, Int((start - 6.0) / max(1.0, self.slotWidth))))
            guard self.tabs.indices.contains(index), let view = self.tabViews[self.tabs[index]] else {
                return
            }
            self.draggedTab = self.tabs[index]
            self.tabsBeforeDrag = self.tabs
            self.grabOffset = view.center.x - start
            self.barView.bringSubviewToFront(view)
            self.feedback.prepare()
            UIView.animate(withDuration: 0.2, animations: {
                view.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
            })
            self.drag(to: point.x)
        case .changed:
            self.drag(to: point.x)
        case .ended, .cancelled, .failed:
            guard let draggedTab = self.draggedTab else {
                return
            }
            self.draggedTab = nil
            let view = self.tabViews[draggedTab]
            UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
                view?.transform = .identity
                self.placeTabs()
            }, completion: nil)
            if self.tabs != self.tabsBeforeDrag {
                self.moved(self.tabs)
            }
        default:
            break
        }
    }

    private func drag(to x: CGFloat) {
        guard let draggedTab = self.draggedTab, let view = self.tabViews[draggedTab], let index = self.tabs.firstIndex(of: draggedTab) else {
            return
        }
        let first = self.center(at: 0).x
        let last = self.center(at: self.tabs.count - 1).x
        let position = max(first, min(last, x + self.grabOffset))
        view.center = CGPoint(x: position, y: self.barView.bounds.height / 2.0)

        let target = max(0, min(self.tabs.count - 1, Int((position - 6.0) / max(1.0, self.slotWidth))))
        if target != index {
            self.tabs.remove(at: index)
            self.tabs.insert(draggedTab, at: target)
            self.feedback.selectionChanged()
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                self.placeTabs()
            }, completion: nil)
        }
    }

    private func placeTabs() {
        for (index, tab) in self.tabs.enumerated() where tab != self.draggedTab {
            self.tabViews[tab]?.center = self.center(at: index)
        }
    }

    func update(presentationData: ItemListPresentationData, tabs: [LuxTab]) {
        let theme = presentationData.theme
        let barTheme = theme.rootController.tabBar
        let barHeight: CGFloat = 62.0
        self.barView.frame = CGRect(x: 16.0, y: floor((self.bounds.height - barHeight) / 2.0), width: max(1.0, self.bounds.width - 32.0), height: barHeight)
        self.barView.layer.cornerRadius = barHeight / 2.0
        self.barView.backgroundColor = theme.list.blocksBackgroundColor
        self.barView.layer.borderColor = theme.list.itemBlocksSeparatorColor.cgColor

        // The finger is on a tab: the new order came from here or will be here in a moment.
        if self.draggedTab == nil {
            let isFirst = self.tabViews.isEmpty
            let previousTabs = self.tabs
            self.tabs = tabs
            for (tab, view) in self.tabViews where !tabs.contains(tab) {
                self.tabViews.removeValue(forKey: tab)
                UIView.animate(withDuration: 0.2, animations: {
                    view.alpha = 0.0
                    view.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                }, completion: { _ in
                    view.removeFromSuperview()
                })
            }
            let size = CGSize(width: self.slotWidth, height: barHeight)
            for (index, tab) in tabs.enumerated() where self.tabViews[tab] == nil {
                let view = LuxTabView(tab: tab)
                self.tabViews[tab] = view
                self.barView.addSubview(view)
                view.updateLayout(size: size)
                view.center = self.center(at: index)
                if !isFirst {
                    view.alpha = 0.0
                    view.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                }
            }
            let place: () -> Void = {
                for (_, view) in self.tabViews {
                    view.alpha = 1.0
                    view.transform = .identity
                    view.updateLayout(size: size)
                }
                self.placeTabs()
            }
            if isFirst || previousTabs == tabs {
                place()
            } else {
                UIView.animate(withDuration: 0.3, delay: 0.0, options: [.curveEaseInOut, .allowUserInteraction], animations: place, completion: nil)
            }
        }

        for (tab, view) in self.tabViews {
            let isSelected = tab == .chats
            view.iconView.tintColor = isSelected ? barTheme.selectedIconColor : barTheme.iconColor
            view.titleLabel.textColor = isSelected ? barTheme.selectedTextColor : barTheme.textColor
            view.titleLabel.text = luxTabTitle(tab, strings: presentationData.strings)
        }
    }
}
