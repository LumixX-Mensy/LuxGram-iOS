import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI

/// The ten styles as small pictures of a chat, one tap switches the app to a style.
final class LuxStylesItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let selected: Int
    let sectionId: ItemListSectionId
    let action: (Int) -> Void

    init(presentationData: ItemListPresentationData, selected: Int, sectionId: ItemListSectionId, action: @escaping (Int) -> Void) {
        self.presentationData = presentationData
        self.selected = selected
        self.sectionId = sectionId
        self.action = action
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        // The cards are views, so the node is made on the main thread.
        Queue.mainQueue().async {
            let node = LuxStylesItemNode()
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
            if let nodeValue = node() as? LuxStylesItemNode {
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

private struct LuxStylesGrid {
    static let sideInset: CGFloat = 16.0
    static let spacing: CGFloat = 12.0
    static let titleHeight: CGFloat = 26.0

    let origin: CGPoint
    let columns: Int
    let picture: CGSize

    init(params: ListViewItemLayoutParams) {
        let width = params.width - params.leftInset - params.rightInset - LuxStylesGrid.sideInset * 2.0
        self.columns = width > 480.0 ? 5 : 3
        let cardWidth = max(1.0, floor((width - LuxStylesGrid.spacing * CGFloat(self.columns - 1)) / CGFloat(self.columns)))
        self.picture = CGSize(width: cardWidth, height: floor(cardWidth * 1.45))
        self.origin = CGPoint(x: params.leftInset + LuxStylesGrid.sideInset, y: 16.0)
    }

    var height: CGFloat {
        let rows = (luxStyles.count + self.columns - 1) / self.columns
        return self.origin.y + CGFloat(rows) * (self.picture.height + LuxStylesGrid.titleHeight + 6.0) + 4.0
    }

    func frame(_ index: Int) -> CGRect {
        let column = CGFloat(index % self.columns)
        let row = CGFloat(index / self.columns)
        return CGRect(
            x: self.origin.x + column * (self.picture.width + LuxStylesGrid.spacing),
            y: self.origin.y + row * (self.picture.height + LuxStylesGrid.titleHeight + 6.0),
            width: self.picture.width,
            height: self.picture.height + LuxStylesGrid.titleHeight
        )
    }
}

final class LuxStylesItemNode: LuxBlockItemNode {
    private let cardsNode: ASDisplayNode
    private var cards: [LuxStyleCardView] = []
    private var item: LuxStylesItem?

    override init() {
        self.cardsNode = ASDisplayNode()

        super.init()

        self.insertContent(self.cardsNode)
    }

    func asyncLayout() -> (_ item: LuxStylesItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        return { [weak self] item, params, neighbors in
            let grid = LuxStylesGrid(params: params)
            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: grid.height), insets: itemListNeighborsGroupedInsets(neighbors, params))
            return (layout, { [weak self] in
                guard let self else {
                    return
                }
                self.item = item
                self.updateBlock(theme: item.presentationData.theme, params: params, neighbors: neighbors, layout: layout)
                self.cardsNode.frame = CGRect(origin: CGPoint(), size: layout.contentSize)
                self.updateCards(item: item, grid: grid)
            })
        }
    }

    private func updateCards(item: LuxStylesItem, grid: LuxStylesGrid) {
        if self.cards.isEmpty {
            for index in luxStyles.indices {
                let card = LuxStyleCardView(index: index, action: { [weak self] in
                    self?.item?.action(index)
                })
                self.cards.append(card)
                self.cardsNode.view.addSubview(card)
            }
        }
        for (index, card) in self.cards.enumerated() {
            card.frame = grid.frame(index)
            card.update(presentationData: item.presentationData, picture: grid.picture, selected: index == item.selected)
        }
    }
}

private final class LuxStyleCardView: UIView {
    private let index: Int
    private let action: () -> Void
    private let pictureView: UIImageView
    private let ringLayer: CALayer
    private let titleLabel: UILabel

    init(index: Int, action: @escaping () -> Void) {
        self.index = index
        self.action = action
        self.pictureView = UIImageView()
        self.ringLayer = CALayer()
        self.titleLabel = UILabel()

        super.init(frame: CGRect())

        self.pictureView.clipsToBounds = true
        self.pictureView.layer.cornerRadius = 14.0
        self.addSubview(self.pictureView)
        self.ringLayer.cornerRadius = 17.0
        self.layer.addSublayer(self.ringLayer)
        self.titleLabel.textAlignment = .center
        self.titleLabel.adjustsFontSizeToFitWidth = true
        self.titleLabel.minimumScaleFactor = 0.8
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action()
    }

    func update(presentationData: ItemListPresentationData, picture: CGSize, selected: Bool) {
        let theme = presentationData.theme
        let title = luxStyles[self.index].title(presentationData.strings)
        self.pictureView.frame = CGRect(origin: CGPoint(), size: picture)
        self.ringLayer.frame = self.pictureView.frame.insetBy(dx: -3.0, dy: -3.0)
        self.ringLayer.borderWidth = selected ? 2.0 : 0.0
        self.ringLayer.borderColor = theme.list.itemAccentColor.cgColor
        self.titleLabel.text = title
        self.titleLabel.font = selected ? Font.semibold(13.0) : Font.regular(13.0)
        self.titleLabel.textColor = selected ? theme.list.itemAccentColor : theme.list.itemPrimaryTextColor
        self.titleLabel.frame = CGRect(x: 0.0, y: picture.height + 5.0, width: picture.width, height: 18.0)
        self.accessibilityLabel = title
        self.accessibilityTraits = selected ? [.button, .selected] : [.button]

        let index = self.index
        let scale = UIScreenScale
        if let image = luxStyleSamples.with({ $0["\(index)-\(Int(picture.width))"] }) {
            self.pictureView.image = image
            return
        }
        Queue.concurrentDefaultQueue().async { [weak self] in
            let image = luxStyleSample(luxStyles[index], size: picture, scale: scale)
            let _ = luxStyleSamples.modify { samples in
                var samples = samples
                samples["\(index)-\(Int(picture.width))"] = image
                return samples
            }
            Queue.mainQueue().async {
                self?.pictureView.image = image
            }
        }
    }
}

/// The samples stay in memory while the app works: there are ten small ones.
private let luxStyleSamples = Atomic<[String: UIImage]>(value: [:])

/// A chat in the colors of the style: the picture behind it and three messages.
private func luxStyleSample(_ style: LuxStyle, size: CGSize, scale: CGFloat) -> UIImage {
    let scene = luxSceneImage(style, size: size, scale: scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
        let context = renderer.cgContext
        scene.draw(in: CGRect(origin: CGPoint(), size: size))

        let height = floor(size.height * 0.115)
        let side = floor(size.width * 0.07)
        let radius = height / 2.0
        let incoming = CGRect(x: side, y: floor(size.height * 0.50), width: floor(size.width * 0.52), height: height)
        let outgoing = [
            CGRect(x: size.width - side - floor(size.width * 0.60), y: incoming.maxY + 6.0, width: floor(size.width * 0.60), height: height),
            CGRect(x: size.width - side - floor(size.width * 0.38), y: incoming.maxY + height + 10.0, width: floor(size.width * 0.38), height: height)
        ]
        UIColor(rgb: style.incoming).setFill()
        UIBezierPath(roundedRect: incoming, cornerRadius: radius).fill()

        let colors = style.outgoing.map { UIColor(rgb: $0).cgColor }
        for bubble in outgoing {
            context.saveGState()
            UIBezierPath(roundedRect: bubble, cornerRadius: radius).addClip()
            if colors.count > 1, let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
                context.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: outgoing[0].minY), end: CGPoint(x: 0.0, y: outgoing[1].maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            } else if let color = colors.first {
                context.setFillColor(color)
                context.fill(bubble)
            }
            context.restoreGState()
        }
    }
}
