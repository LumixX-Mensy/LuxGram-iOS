import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import LegacyComponents
import ItemListUI

/// What a slider of the settings shows: a whole number between two others.
struct LuxSlider: Equatable {
    let value: Int32
    let minimum: Int32
    let maximum: Int32
    /// The words under the ends and above the middle.
    let left: String
    let right: String
    let text: String
    /// Three avatars with these corners above the slider, zero is a square and a hundred is a circle.
    let showsCorners: Bool
}

final class LuxSliderItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let slider: LuxSlider
    let sectionId: ItemListSectionId
    let updated: (Int32) -> Void

    init(presentationData: ItemListPresentationData, slider: LuxSlider, sectionId: ItemListSectionId, updated: @escaping (Int32) -> Void) {
        self.presentationData = presentationData
        self.slider = slider
        self.sectionId = sectionId
        self.updated = updated
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        // The slider is a view, so the node is made on the main thread.
        Queue.mainQueue().async {
            let node = LuxSliderItemNode()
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
            if let nodeValue = node() as? LuxSliderItemNode {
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

final class LuxSliderItemNode: LuxBlockItemNode {
    private let contentNode: ASDisplayNode
    private var contentView: LuxSliderView?
    private var item: LuxSliderItem?

    override init() {
        self.contentNode = ASDisplayNode()

        super.init()

        self.insertContent(self.contentNode)
    }

    func asyncLayout() -> (_ item: LuxSliderItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        return { [weak self] item, params, neighbors in
            let height: CGFloat = item.slider.showsCorners ? 168.0 : 88.0
            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: height), insets: itemListNeighborsGroupedInsets(neighbors, params))
            return (layout, { [weak self] in
                guard let self else {
                    return
                }
                self.item = item
                self.updateBlock(theme: item.presentationData.theme, params: params, neighbors: neighbors, layout: layout)
                self.contentNode.frame = CGRect(origin: CGPoint(), size: layout.contentSize)

                let contentView: LuxSliderView
                if let current = self.contentView {
                    contentView = current
                } else {
                    contentView = LuxSliderView(updated: { [weak self] value in
                        self?.item?.updated(value)
                    })
                    self.contentView = contentView
                    self.contentNode.view.addSubview(contentView)
                }
                contentView.frame = CGRect(x: params.leftInset, y: 0.0, width: params.width - params.leftInset - params.rightInset, height: height)
                contentView.update(theme: item.presentationData.theme, slider: item.slider)
            })
        }
    }
}

private final class LuxSliderView: UIView {
    private let updated: (Int32) -> Void
    private let sliderView: TGPhotoEditorSliderView
    private let leftLabel: UILabel
    private let rightLabel: UILabel
    private let textLabel: UILabel
    private var cornerViews: [UILabel] = []
    private var value: Int32 = 0
    private weak var theme: PresentationTheme?

    init(updated: @escaping (Int32) -> Void) {
        self.updated = updated
        self.sliderView = TGPhotoEditorSliderView()
        self.leftLabel = UILabel()
        self.rightLabel = UILabel()
        self.textLabel = UILabel()

        super.init(frame: CGRect())

        self.leftLabel.font = Font.regular(13.0)
        self.rightLabel.font = Font.regular(13.0)
        self.rightLabel.textAlignment = .right
        self.textLabel.font = Font.semibold(15.0)
        self.textLabel.textAlignment = .center
        self.addSubview(self.leftLabel)
        self.addSubview(self.rightLabel)
        self.addSubview(self.textLabel)

        self.sliderView.enablePanHandling = true
        self.sliderView.trackCornerRadius = 2.0
        self.sliderView.lineSize = 4.0
        self.sliderView.minimumValue = 0.0
        self.sliderView.maximumValue = 100.0
        self.sliderView.startValue = 0.0
        self.sliderView.disablesInteractiveTransitionGestureRecognizer = true
        self.sliderView.addTarget(self, action: #selector(self.sliderChanged), for: .valueChanged)
        self.addSubview(self.sliderView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func sliderChanged() {
        let value = Int32(self.sliderView.value.rounded())
        if value != self.value {
            self.value = value
            self.updated(value)
        }
    }

    func update(theme: PresentationTheme, slider: LuxSlider) {
        let size = self.bounds.size
        if self.theme !== theme {
            self.theme = theme
            self.leftLabel.textColor = theme.list.itemSecondaryTextColor
            self.rightLabel.textColor = theme.list.itemSecondaryTextColor
            self.textLabel.textColor = theme.list.itemPrimaryTextColor
            self.sliderView.backgroundColor = theme.list.itemBlocksBackgroundColor
            self.sliderView.backColor = theme.list.itemSwitchColors.frameColor
            self.sliderView.startColor = theme.list.itemSwitchColors.frameColor
            self.sliderView.trackColor = theme.list.itemAccentColor
            self.sliderView.knobImage = PresentationResourcesItemList.knobImage(theme)
        }

        var top: CGFloat = 0.0
        if slider.showsCorners {
            self.updateCorners(theme: theme, corners: slider.value, width: size.width)
            top = 80.0
        }

        self.leftLabel.text = slider.left
        self.rightLabel.text = slider.right
        self.textLabel.text = slider.text
        self.leftLabel.frame = CGRect(x: 18.0, y: top + 14.0, width: 100.0, height: 18.0)
        self.rightLabel.frame = CGRect(x: size.width - 118.0, y: top + 14.0, width: 100.0, height: 18.0)
        self.textLabel.frame = CGRect(x: 118.0, y: top + 13.0, width: max(1.0, size.width - 236.0), height: 20.0)

        self.sliderView.frame = CGRect(x: 15.0, y: top + 37.0, width: max(1.0, size.width - 30.0), height: 44.0)
        self.sliderView.minimumValue = CGFloat(slider.minimum)
        self.sliderView.maximumValue = CGFloat(slider.maximum)
        self.sliderView.startValue = CGFloat(slider.minimum)
        // While the finger is on the slider it knows its place itself.
        if self.value != slider.value || Int32(self.sliderView.value.rounded()) != slider.value {
            self.value = slider.value
            self.sliderView.value = CGFloat(slider.value)
        }
    }

    private func updateCorners(theme: PresentationTheme, corners: Int32, width: CGFloat) {
        let side: CGFloat = 56.0
        let spacing: CGFloat = 18.0
        let colors: [UInt32] = [0xFF8A45, 0x2FA4FF, 0x9B5DE5]
        let letters = ["L", "U", "X"]
        if self.cornerViews.isEmpty {
            for index in 0 ..< colors.count {
                let view = UILabel()
                view.text = letters[index]
                view.textAlignment = .center
                view.textColor = UIColor.white
                view.font = Font.semibold(24.0)
                view.backgroundColor = UIColor(rgb: colors[index])
                view.clipsToBounds = true
                self.cornerViews.append(view)
                self.addSubview(view)
            }
        }
        let total = side * CGFloat(colors.count) + spacing * CGFloat(colors.count - 1)
        var x = floor((width - total) / 2.0)
        for view in self.cornerViews {
            view.frame = CGRect(x: x, y: 18.0, width: side, height: side)
            view.layer.cornerRadius = floor(side * 0.5 * CGFloat(corners) / 100.0)
            x += side + spacing
        }
    }
}
