import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import AppBundle
import ItemListUI

/// A picture of a row: its name among the pictures of Telegram's settings and the color behind it.
struct LuxIcon: Equatable {
    let name: String
    let color: UInt32
}

/// The pictures are drawn once: a row that gets the same picture again is not laid out anew.
private let luxIcons = Atomic<[String: UIImage]>(value: [:])

func luxIconImage(_ icon: LuxIcon) -> UIImage? {
    let key = "\(icon.name)-\(icon.color)"
    if let image = luxIcons.with({ $0[key] }) {
        return image
    }
    guard let image = renderSettingsIcon(name: "Item List/Icons/\(icon.name)", backgroundColors: [UIColor(rgb: icon.color)]) else {
        return nil
    }
    let _ = luxIcons.modify { icons in
        var icons = icons
        icons[key] = image
        return icons
    }
    return image
}

/// What works right now, one tap switches it.
struct LuxStatusCard: Equatable {
    let icon: LuxIcon
    let title: String
    let state: String
    let isOn: Bool
}

/// The top of the settings: the icon, the version and three cards.
final class LuxHeaderItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let version: String
    let cards: [LuxStatusCard]
    let sectionId: ItemListSectionId
    let action: (Int) -> Void

    init(presentationData: ItemListPresentationData, version: String, cards: [LuxStatusCard], sectionId: ItemListSectionId, action: @escaping (Int) -> Void) {
        self.presentationData = presentationData
        self.version = version
        self.cards = cards
        self.sectionId = sectionId
        self.action = action
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        // The cards are views, so the node is made on the main thread.
        Queue.mainQueue().async {
            let node = LuxHeaderItemNode()
            let makeLayout = node.asyncLayout()
            async {
                let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

                node.contentSize = layout.contentSize
                node.insets = layout.insets

                Queue.mainQueue().async {
                    completion(node, {
                        return (nil, { _ in apply() })
                    })
                }
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? LuxHeaderItemNode {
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

final class LuxHeaderItemNode: LuxBlockItemNode {
    private let contentNode: ASDisplayNode
    private var iconView: UIImageView?
    private var titleLabel: UILabel?
    private var versionLabel: UILabel?
    private var cards: [LuxStatusCardView] = []
    private var item: LuxHeaderItem?

    override init() {
        self.contentNode = ASDisplayNode()

        super.init()

        self.insertContent(self.contentNode)
    }

    func asyncLayout() -> (_ item: LuxHeaderItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        return { [weak self] item, params, neighbors in
            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: 262.0), insets: itemListNeighborsGroupedInsets(neighbors, params))
            return (layout, { [weak self] in
                guard let self else {
                    return
                }
                self.item = item
                self.updateBlock(theme: item.presentationData.theme, params: params, neighbors: neighbors, layout: layout)
                self.contentNode.frame = CGRect(origin: CGPoint(), size: layout.contentSize)
                self.updateContent(item: item, params: params)
            })
        }
    }

    private func makeContent(item: LuxHeaderItem) {
        let iconView = UIImageView()
        iconView.image = UIImage(named: "LuxViolet", in: getAppBundle(), compatibleWith: nil)
        iconView.contentMode = .scaleAspectFill
        iconView.clipsToBounds = true
        iconView.layer.cornerRadius = 15.0
        iconView.layer.cornerCurve = .continuous
        self.contentNode.view.addSubview(iconView)
        self.iconView = iconView

        let titleLabel = UILabel()
        titleLabel.text = "LuxGram"
        titleLabel.font = Font.bold(23.0)
        titleLabel.textAlignment = .center
        self.contentNode.view.addSubview(titleLabel)
        self.titleLabel = titleLabel

        let versionLabel = UILabel()
        versionLabel.font = Font.regular(14.0)
        versionLabel.textAlignment = .center
        self.contentNode.view.addSubview(versionLabel)
        self.versionLabel = versionLabel

        for index in item.cards.indices {
            let card = LuxStatusCardView(action: { [weak self] in
                self?.item?.action(index)
            })
            self.contentNode.view.addSubview(card)
            self.cards.append(card)
        }
    }

    private func updateContent(item: LuxHeaderItem, params: ListViewItemLayoutParams) {
        if self.iconView == nil {
            self.makeContent(item: item)
        }
        let theme = item.presentationData.theme
        let left = params.leftInset + 16.0
        let width = max(1.0, params.width - params.leftInset - params.rightInset - 32.0)

        self.iconView?.frame = CGRect(x: left + floor((width - 68.0) / 2.0), y: 18.0, width: 68.0, height: 68.0)
        self.titleLabel?.textColor = theme.list.itemPrimaryTextColor
        self.titleLabel?.frame = CGRect(x: left, y: 93.0, width: width, height: 28.0)
        self.versionLabel?.text = item.version
        self.versionLabel?.textColor = theme.list.itemSecondaryTextColor
        self.versionLabel?.frame = CGRect(x: left, y: 121.0, width: width, height: 18.0)

        let spacing: CGFloat = 10.0
        let count = CGFloat(max(1, self.cards.count))
        let cardWidth = floor((width - spacing * (count - 1.0)) / count)
        for (index, card) in self.cards.enumerated() {
            guard index < item.cards.count else {
                break
            }
            card.frame = CGRect(x: left + CGFloat(index) * (cardWidth + spacing), y: 152.0, width: cardWidth, height: 94.0)
            card.update(theme: theme, card: item.cards[index])
        }
    }
}

private final class LuxStatusCardView: UIView {
    private let action: () -> Void
    private let iconView: UIImageView
    private let titleLabel: UILabel
    private let stateLabel: UILabel

    init(action: @escaping () -> Void) {
        self.action = action
        self.iconView = UIImageView()
        self.titleLabel = UILabel()
        self.stateLabel = UILabel()

        super.init(frame: CGRect())

        self.layer.cornerRadius = 18.0
        self.layer.cornerCurve = .continuous
        for label in [self.titleLabel, self.stateLabel] {
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
            self.addSubview(label)
        }
        self.titleLabel.font = Font.semibold(13.0)
        self.stateLabel.font = Font.regular(12.0)
        self.addSubview(self.iconView)

        self.isAccessibilityElement = true
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action()
    }

    func update(theme: PresentationTheme, card: LuxStatusCard) {
        let size = self.bounds.size
        self.backgroundColor = card.isOn ? UIColor(rgb: card.icon.color, alpha: 0.16) : theme.list.itemSecondaryTextColor.withAlphaComponent(0.1)
        self.iconView.image = luxIconImage(card.isOn ? card.icon : LuxIcon(name: card.icon.name, color: 0x8E8E93))
        self.iconView.frame = CGRect(x: floor((size.width - 30.0) / 2.0), y: 12.0, width: 30.0, height: 30.0)
        self.titleLabel.text = card.title
        self.titleLabel.textColor = theme.list.itemPrimaryTextColor
        self.titleLabel.frame = CGRect(x: 6.0, y: 48.0, width: max(1.0, size.width - 12.0), height: 17.0)
        self.stateLabel.text = card.state
        self.stateLabel.textColor = theme.list.itemSecondaryTextColor
        self.stateLabel.frame = CGRect(x: 6.0, y: 66.0, width: max(1.0, size.width - 12.0), height: 16.0)
        self.accessibilityLabel = "\(card.title), \(card.state)"
        self.accessibilityTraits = card.isOn ? [.button, .selected] : [.button]
    }
}
