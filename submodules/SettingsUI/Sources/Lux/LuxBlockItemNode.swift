import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramPresentationData
import ItemListUI

/// A block of a settings page with something of LuxGram's own inside.
class LuxBlockItemNode: ListViewItemNode, ItemListItemNode {
    private let backgroundNode: ASDisplayNode
    private let topStripeNode: ASDisplayNode
    private let bottomStripeNode: ASDisplayNode
    private let maskNode: ASImageNode

    var tag: ItemListItemTag? {
        return nil
    }

    init() {
        self.backgroundNode = ASDisplayNode()
        self.backgroundNode.isLayerBacked = true

        self.topStripeNode = ASDisplayNode()
        self.topStripeNode.isLayerBacked = true

        self.bottomStripeNode = ASDisplayNode()
        self.bottomStripeNode.isLayerBacked = true

        self.maskNode = ASImageNode()
        self.maskNode.isUserInteractionEnabled = false

        super.init(layerBacked: false)

        self.addSubnode(self.backgroundNode)
        self.addSubnode(self.topStripeNode)
        self.addSubnode(self.bottomStripeNode)
        self.addSubnode(self.maskNode)
    }

    /// What the block holds goes under the rounded corners.
    func insertContent(_ node: ASDisplayNode) {
        self.insertSubnode(node, belowSubnode: self.topStripeNode)
    }

    func updateBlock(theme: PresentationTheme, params: ListViewItemLayoutParams, neighbors: ItemListNeighbors, layout: ListViewItemNodeLayout) {
        let separatorHeight = UIScreenPixel
        let contentHeight = layout.contentSize.height
        let hasCorners = itemListHasRoundedBlockLayout(params)

        self.backgroundNode.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.topStripeNode.backgroundColor = theme.list.itemBlocksSeparatorColor
        self.bottomStripeNode.backgroundColor = theme.list.itemBlocksSeparatorColor

        var hasTopCorners = false
        var hasBottomCorners = false
        switch neighbors.top {
        case .sameSection(false):
            self.topStripeNode.isHidden = true
        default:
            hasTopCorners = true
            self.topStripeNode.isHidden = hasCorners
        }
        var bottomStripeInset: CGFloat = 0.0
        var bottomStripeOffset: CGFloat = 0.0
        switch neighbors.bottom {
        case .sameSection(false):
            bottomStripeInset = params.leftInset + 16.0
            bottomStripeOffset = -separatorHeight
            self.bottomStripeNode.isHidden = false
        default:
            hasBottomCorners = true
            self.bottomStripeNode.isHidden = hasCorners
        }
        self.maskNode.image = hasCorners ? PresentationResourcesItemList.cornersImage(theme, top: hasTopCorners, bottom: hasBottomCorners, glass: true) : nil

        let topInset = min(layout.insets.top, separatorHeight)
        let bottomInset = min(layout.insets.bottom, separatorHeight)
        self.backgroundNode.frame = CGRect(x: 0.0, y: -topInset, width: params.width, height: contentHeight + topInset + bottomInset)
        self.maskNode.frame = self.backgroundNode.frame.inset(by: UIEdgeInsets(top: 0.0, left: params.leftInset, bottom: 0.0, right: params.rightInset))
        self.topStripeNode.frame = CGRect(x: 0.0, y: -topInset, width: params.width, height: separatorHeight)
        self.bottomStripeNode.frame = CGRect(x: bottomStripeInset, y: contentHeight + bottomStripeOffset, width: max(0.0, params.width - bottomStripeInset - params.rightInset - 16.0), height: separatorHeight)
    }

    override func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.4)
    }

    override func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
    }
}
