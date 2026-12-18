import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import AccountContext
import WallpaperBackgroundNode
import SGSimpleSettings
import SGStrings
import AyuGramEffects
import ChatMessageBackground

final class AyuGramGlassBubblesPreviewItem: ListViewItem, ItemListItem {
    let context: AccountContext
    let data: ItemListPresentationData
    let tinted: Bool
    let clarity: Int32
    let physics: Bool
    let sectionId: ItemListSectionId
    var isAlwaysPlain: Bool { true }

    init(context: AccountContext, data: ItemListPresentationData, tinted: Bool, clarity: Int32, physics: Bool, sectionId: ItemListSectionId) {
        self.context = context
        self.data = data
        self.tinted = tinted
        self.clarity = clarity
        self.physics = physics
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = AyuGramGlassBubblesPreviewNode()
            let layout = node.update(self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? AyuGramGlassBubblesPreviewNode else {
                return
            }
            completion(node.update(self, params: params), { _ in })
        }
    }
}

private final class AyuGramGlassBubblesPreviewBubble: UIView {
    let outgoing: Bool
    let glass = AyuGramNativeBubbleGlassView(frame: CGRect())
    let label = UILabel()
    let time = UILabel()

    init(outgoing: Bool) {
        self.outgoing = outgoing
        super.init(frame: CGRect())
        self.isUserInteractionEnabled = false
        self.label.font = ayuUIFont(15)
        self.label.numberOfLines = 0
        self.time.font = ayuUIFont(11)
        self.time.textAlignment = .right
        self.addSubview(self.glass)
        self.addSubview(self.label)
        self.addSubview(self.time)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(text: String, time: String, theme: PresentationTheme, bubbleCorners: PresentationChatBubbleCorners, tinted: Bool, maxWidth: CGFloat) -> CGSize {
        let colors = self.outgoing ? theme.chat.message.outgoing : theme.chat.message.incoming
        self.label.text = text
        self.label.textColor = colors.primaryTextColor
        self.time.text = time
        self.time.textColor = colors.secondaryTextColor
        let timeWidth = ceil(self.time.sizeThatFits(CGSize(width: 60.0, height: 20.0)).width)
        let textSize = self.label.sizeThatFits(CGSize(width: maxWidth - 24.0, height: .greatestFiniteMagnitude))
        let textWidth = ceil(textSize.width)
        let textHeight = ceil(textSize.height)
        let width = min(maxWidth, max(textWidth + 24.0, timeWidth + 24.0))
        let size = CGSize(width: width, height: textHeight + 28.0)
        self.label.frame = CGRect(x: 12.0, y: 8.0, width: width - 24.0, height: textHeight)
        self.time.frame = CGRect(x: width - 12.0 - timeWidth, y: textHeight + 9.0, width: timeWidth, height: 14.0)
        self.glass.frame = CGRect(origin: CGPoint(), size: size)
        let type: ChatMessageBackgroundType = self.outgoing ? .outgoing(.None) : .incoming(.None)
        let corners = ayuGramGlassCorners(type: type, bubbleCorners: bubbleCorners) ?? AyuGramBubbleGlassCorners(topLeft: 16.0, topRight: 16.0, bottomLeft: 16.0, bottomRight: 16.0)
        let tint = AyuGramNativeBubbleGlassView.tint(fillColors: colors.bubble.withWallpaper.fill, fallback: theme.list.itemAccentColor)
        self.glass.update(tint: tint, tinted: tinted, isDark: theme.overallDarkAppearance, corners: corners)
        return size
    }
}

private final class AyuGramGlassBubblesPreviewNode: ListViewItemNode {
    private let card = UIView()
    private let screen = UIView()
    private var backgroundNode: WallpaperBackgroundNode?
    private let incoming = AyuGramGlassBubblesPreviewBubble(outgoing: false)
    private let outgoing = AyuGramGlassBubblesPreviewBubble(outgoing: true)
    private let captionLabel = UILabel()
    private let pressRecognizer = AyuGramGlassPressRecognizer()
    private var pressStart = CGPoint()
    private weak var pressedBubble: AyuGramGlassBubblesPreviewBubble?

    init() {
        super.init(layerBacked: false)
        self.card.clipsToBounds = true
        self.card.layer.cornerRadius = 26.0
        self.card.layer.cornerCurve = .continuous
        self.view.addSubview(self.card)
        self.screen.clipsToBounds = true
        self.screen.layer.cornerRadius = 20.0
        self.screen.layer.cornerCurve = .continuous
        self.card.addSubview(self.screen)
        self.screen.addSubview(self.incoming)
        self.screen.addSubview(self.outgoing)
        self.captionLabel.font = ayuUIFont(12)
        self.captionLabel.textAlignment = .center
        self.captionLabel.numberOfLines = 0
        self.card.addSubview(self.captionLabel)

        self.pressRecognizer.began = { [weak self] point in
            guard let self, AyuGramGlassPhysics.isEnabled else {
                return false
            }
            var target: AyuGramGlassBubblesPreviewBubble?
            for bubble in [self.incoming, self.outgoing] where CGRect(x: bubble.center.x - bubble.bounds.width * 0.5, y: bubble.center.y - bubble.bounds.height * 0.5, width: bubble.bounds.width, height: bubble.bounds.height).insetBy(dx: -6.0, dy: -6.0).contains(point) {
                target = bubble
            }
            guard let target else {
                return false
            }
            self.pressStart = point
            self.pressedBubble = target
            AyuGramGlassPhysics.press(layers: [target.layer], at: point, in: self.screen)
            return true
        }
        self.pressRecognizer.moved = { [weak self] point in
            guard let self, let bubble = self.pressedBubble else {
                return
            }
            AyuGramGlassPhysics.drag(layers: [bubble.layer], from: self.pressStart, to: point, in: self.screen)
        }
        self.pressRecognizer.ended = { [weak self] in
            guard let self, let bubble = self.pressedBubble else {
                return
            }
            self.pressedBubble = nil
            AyuGramGlassPhysics.release(layers: [bubble.layer])
        }
        self.screen.addGestureRecognizer(self.pressRecognizer)
    }

    func update(_ item: AyuGramGlassBubblesPreviewItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let presentationData = item.context.sharedContext.currentPresentationData.with { $0 }
        let theme = item.data.theme
        let locale = item.data.strings.baseLanguageCode
        let width = max(200.0, params.width - params.leftInset - params.rightInset - 32.0)
        let screenInset: CGFloat = 10.0
        let screenWidth = width - screenInset * 2.0
        let sidePadding: CGFloat = 12.0
        let verticalPadding: CGFloat = 22.0
        let gap: CGFloat = 10.0
        let bubbleWidth = min(screenWidth - sidePadding * 2.0 - 40.0, 280.0)

        let incomingSize = self.incoming.apply(text: i18n("Ayu.Effects.GlassBubblesPreview.Incoming", locale), time: "21:14", theme: theme, bubbleCorners: presentationData.chatBubbleCorners, tinted: item.tinted, maxWidth: bubbleWidth)
        let outgoingSize = self.outgoing.apply(text: i18n("Ayu.Effects.GlassBubblesPreview.Outgoing", locale), time: "21:15", theme: theme, bubbleCorners: presentationData.chatBubbleCorners, tinted: item.tinted, maxWidth: bubbleWidth)

        let screenHeight = ceil(verticalPadding * 2.0 + incomingSize.height + gap + outgoingSize.height)
        let screenSize = CGSize(width: screenWidth, height: screenHeight)

        self.captionLabel.text = i18n(item.physics ? "Ayu.Effects.GlassBubblesPreview.CaptionPhysics" : "Ayu.Effects.GlassBubblesPreview.Caption", locale)
        self.captionLabel.textColor = theme.list.itemSecondaryTextColor
        let captionHeight = ceil(self.captionLabel.sizeThatFits(CGSize(width: width - 32.0, height: .greatestFiniteMagnitude)).height)
        let cardHeight = screenInset + screenHeight + 8.0 + captionHeight + 10.0

        self.card.frame = CGRect(x: params.leftInset + 16.0, y: 12.0, width: width, height: cardHeight)
        self.card.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.screen.frame = CGRect(origin: CGPoint(x: screenInset, y: screenInset), size: screenSize)

        let backgroundNode: WallpaperBackgroundNode
        if let current = self.backgroundNode {
            backgroundNode = current
        } else {
            backgroundNode = createWallpaperBackgroundNode(context: item.context, forChatDisplay: false)
            backgroundNode.isUserInteractionEnabled = false
            self.backgroundNode = backgroundNode
            self.screen.insertSubview(backgroundNode.view, at: 0)
        }
        backgroundNode.update(wallpaper: presentationData.chatWallpaper, animated: false)
        backgroundNode.updateBubbleTheme(bubbleTheme: presentationData.theme, bubbleCorners: presentationData.chatBubbleCorners)
        backgroundNode.frame = CGRect(origin: CGPoint(), size: screenSize)
        backgroundNode.updateLayout(size: screenSize, displayMode: .aspectFill, transition: .immediate)

        if self.pressedBubble == nil {
            self.incoming.layer.removeAllAnimations()
            self.outgoing.layer.removeAllAnimations()
            self.incoming.layer.transform = CATransform3DIdentity
            self.outgoing.layer.transform = CATransform3DIdentity
        }
        let incomingFrame = CGRect(origin: CGPoint(x: sidePadding, y: verticalPadding), size: incomingSize)
        let outgoingFrame = CGRect(origin: CGPoint(x: screenWidth - sidePadding - outgoingSize.width, y: verticalPadding + incomingSize.height + gap), size: outgoingSize)
        self.incoming.bounds = CGRect(origin: CGPoint(), size: incomingFrame.size)
        self.incoming.center = CGPoint(x: incomingFrame.midX, y: incomingFrame.midY)
        self.outgoing.bounds = CGRect(origin: CGPoint(), size: outgoingFrame.size)
        self.outgoing.center = CGPoint(x: outgoingFrame.midX, y: outgoingFrame.midY)

        self.captionLabel.frame = CGRect(x: 16.0, y: screenInset + screenHeight + 8.0, width: width - 32.0, height: captionHeight)

        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: cardHeight + 24.0), insets: .zero)
    }
}
