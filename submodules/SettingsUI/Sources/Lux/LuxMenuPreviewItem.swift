import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import AppBundle

/// Two menus of a message the way they will open. What the user hides disappears from them at once.
final class LuxMenuPreviewItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let hidden: [String]
    let sectionId: ItemListSectionId

    init(presentationData: ItemListPresentationData, hidden: [String], sectionId: ItemListSectionId) {
        self.presentationData = presentationData
        self.hidden = hidden
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = LuxMenuPreviewItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

            node.contentSize = layout.contentSize
            node.insets = layout.insets

            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply(false) })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? LuxMenuPreviewItemNode {
                let makeLayout = nodeValue.asyncLayout()

                async {
                    let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                    Queue.mainQueue().async {
                        completion(layout, { _ in
                            apply(true)
                        })
                    }
                }
            }
        }
    }
}

private struct LuxMenuSample {
    let en: String
    let ru: String
    let items: [LuxMenuItem]
}

/// Together the two menus have every item that can be hidden.
private let luxMenuSamples: [LuxMenuSample] = [
    LuxMenuSample(en: "Your text", ru: "Твой текст", items: [.reply, .copy, .translate, .speak, .edit, .pin, .forward, .history, .delete, .select]),
    LuxMenuSample(en: "Photo in a group", ru: "Фото в группе", items: [.reply, .save, .stickers, .thread, .copyLink, .forward, .report, .block, .delete, .select])
]

private let luxMenuRowHeight: CGFloat = 25.0
private let luxMenuTitleHeight: CGFloat = 30.0
private let luxMenuPadding: CGFloat = 7.0

final class LuxMenuPreviewItemNode: LuxBlockItemNode {
    private let pictureNode: ASImageNode
    private var shownHidden: [String]?

    override init() {
        self.pictureNode = ASImageNode()
        self.pictureNode.displaysAsynchronously = false
        self.pictureNode.displayWithoutProcessing = true
        self.pictureNode.isUserInteractionEnabled = false

        super.init()

        self.insertContent(self.pictureNode)
    }

    func asyncLayout() -> (_ item: LuxMenuPreviewItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, (Bool) -> Void) {
        return { [weak self] item, params, neighbors in
            let rows = luxMenuSamples.map { $0.items.count }.max() ?? 0
            let height = luxMenuTitleHeight + luxMenuPadding * 2.0 + CGFloat(rows) * luxMenuRowHeight + 16.0
            let size = CGSize(width: max(1.0, params.width - params.leftInset - params.rightInset), height: height)
            let image = luxMenuPreviewImage(presentationData: item.presentationData, hidden: item.hidden, size: size)

            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: height), insets: itemListNeighborsGroupedInsets(neighbors, params))
            return (layout, { [weak self] animated in
                guard let self else {
                    return
                }
                self.updateBlock(theme: item.presentationData.theme, params: params, neighbors: neighbors, layout: layout)

                let frame = CGRect(origin: CGPoint(x: params.leftInset, y: 0.0), size: size)
                if animated, let previous = self.shownHidden, previous != item.hidden, let previousImage = self.pictureNode.image {
                    let fadingNode = ASImageNode()
                    fadingNode.displaysAsynchronously = false
                    fadingNode.displayWithoutProcessing = true
                    fadingNode.isUserInteractionEnabled = false
                    fadingNode.image = previousImage
                    fadingNode.frame = self.pictureNode.frame
                    self.insertContent(fadingNode)
                    fadingNode.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.25, removeOnCompletion: false, completion: { [weak fadingNode] _ in
                        fadingNode?.removeFromSupernode()
                    })
                    self.pictureNode.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.25)
                }
                self.shownHidden = item.hidden
                self.pictureNode.image = image
                self.pictureNode.frame = frame
            })
        }
    }
}

private func luxMenuPreviewImage(presentationData: ItemListPresentationData, hidden: [String], size: CGSize) -> UIImage {
    let theme = presentationData.theme
    let strings = presentationData.strings
    let titleFont = Font.semibold(13.0)
    let font = Font.regular(13.0)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail

    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
        let context = renderer.cgContext
        let gap: CGFloat = 12.0
        let count = CGFloat(luxMenuSamples.count)
        let width = floor((size.width - 16.0 * 2.0 - gap * (count - 1.0)) / count)
        for (index, sample) in luxMenuSamples.enumerated() {
            let x = 16.0 + CGFloat(index) * (width + gap)
            (luxString(strings, en: sample.en, ru: sample.ru) as NSString).draw(
                with: CGRect(x: x + 4.0, y: 8.0, width: width - 8.0, height: 18.0),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: [.font: titleFont, .foregroundColor: theme.list.itemSecondaryTextColor, .paragraphStyle: paragraph],
                context: nil
            )

            let items = sample.items.filter { !hidden.contains($0.rawValue) }
            let panel = CGRect(x: x, y: luxMenuTitleHeight, width: width, height: luxMenuPadding * 2.0 + CGFloat(max(items.count, 1)) * luxMenuRowHeight)
            let shape = UIBezierPath(roundedRect: panel, cornerRadius: 16.0)
            context.saveGState()
            theme.list.blocksBackgroundColor.setFill()
            shape.fill()
            theme.contextMenu.backgroundColor.setFill()
            shape.fill()
            theme.list.itemBlocksSeparatorColor.setStroke()
            shape.lineWidth = UIScreenPixel
            shape.stroke()
            context.restoreGState()

            if items.isEmpty {
                (luxString(strings, en: "No items", ru: "Пунктов нет") as NSString).draw(
                    with: CGRect(x: x + 14.0, y: panel.minY + luxMenuPadding + 4.0, width: width - 28.0, height: 18.0),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: [.font: font, .foregroundColor: theme.contextMenu.secondaryColor, .paragraphStyle: paragraph],
                    context: nil
                )
            }
            for (row, item) in items.enumerated() {
                let y = panel.minY + luxMenuPadding + CGFloat(row) * luxMenuRowHeight
                let color = item.isDestructive ? theme.contextMenu.destructiveColor : theme.contextMenu.primaryColor
                if let icon = generateTintedImage(image: UIImage(bundleImageName: item.iconName), color: color) {
                    let fitted = icon.size.aspectFitted(CGSize(width: 17.0, height: 17.0))
                    icon.draw(in: CGRect(x: x + 10.0 + floor((18.0 - fitted.width) / 2.0), y: y + floor((luxMenuRowHeight - fitted.height) / 2.0), width: fitted.width, height: fitted.height))
                }
                ((item.titles(strings).first ?? "") as NSString).draw(
                    with: CGRect(x: x + 35.0, y: y + 4.0, width: width - 35.0 - 8.0, height: 18.0),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph],
                    context: nil
                )
            }
        }
    }
}
