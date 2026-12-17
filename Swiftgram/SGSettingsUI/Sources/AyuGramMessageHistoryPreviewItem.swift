import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import ComponentFlow
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AccountContext
import AvatarNode
import ContextUI
import GlassBackgroundComponent
import WallpaperBackgroundNode
import SGSimpleSettings
import SGStrings

final class AyuGramDeletedEditedPreviewItem: ListViewItem, ItemListItem {
    let context: AccountContext
    let data: ItemListPresentationData
    let dimmed: Bool
    let sectionId: ItemListSectionId
    let openHistory: ([AyuGramHistoryEntry]) -> Void
    let presentInGlobalOverlay: (ViewController) -> Void
    var isAlwaysPlain: Bool { true }

    init(context: AccountContext, data: ItemListPresentationData, dimmed: Bool, sectionId: ItemListSectionId, openHistory: @escaping ([AyuGramHistoryEntry]) -> Void, presentInGlobalOverlay: @escaping (ViewController) -> Void) {
        self.context = context
        self.data = data
        self.dimmed = dimmed
        self.sectionId = sectionId
        self.openHistory = openHistory
        self.presentInGlobalOverlay = presentInGlobalOverlay
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = AyuGramDeletedEditedPreviewNode()
            let layout = node.update(self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? AyuGramDeletedEditedPreviewNode else {
                return
            }
            completion(node.update(self, params: params), { _ in })
        }
    }
}

private let ayuHistoryPreviewHeaderHeight: CGFloat = 52.0
private let ayuHistoryPreviewPillSize: CGFloat = 40.0
private let ayuHistoryPreviewSideInset: CGFloat = 10.0
private let ayuHistoryPreviewAvatarInset: CGFloat = 3.0

private func ayuHistoryPreviewBackArrow(side: CGFloat, color: UIColor) -> UIImage? {
    let scale = side / 44.0
    return generateImage(CGSize(width: side, height: side), rotatedContext: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(2.0)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let top = CGPoint(x: 24.6 * scale, y: 14.0 * scale)
        context.move(to: top)
        context.addLine(to: CGPoint(x: 17.0 * scale, y: size.height * 0.5))
        context.addLine(to: CGPoint(x: top.x, y: size.height - top.y))
        context.strokePath()
    })
}

private func ayuHistoryPreviewFindContextNode(_ node: ASDisplayNode) -> ContextExtractedContentContainingNode? {
    var queue: [ASDisplayNode] = node.subnodes ?? []
    while !queue.isEmpty {
        let current = queue.removeFirst()
        if let current = current as? ContextExtractedContentContainingNode {
            return current
        }
        queue.append(contentsOf: current.subnodes ?? [])
    }
    return nil
}

private final class AyuGramHistoryPreviewExtractedSource: ContextExtractedContentSource {
    let keepInPlace: Bool = false
    let ignoreContentTouches: Bool = true
    let blurBackground: Bool = true
    private let sourceNode: ContextExtractedContentContainingNode

    init(sourceNode: ContextExtractedContentContainingNode) {
        self.sourceNode = sourceNode
    }

    func takeView() -> ContextControllerTakeViewInfo? {
        return ContextControllerTakeViewInfo(containingItem: .node(self.sourceNode), contentAreaInScreenSpace: mainWindowScreenBounds)
    }

    func putBack() -> ContextControllerPutBackViewInfo? {
        return ContextControllerPutBackViewInfo(contentAreaInScreenSpace: mainWindowScreenBounds)
    }
}

private final class AyuGramDeletedEditedPreviewNode: ListViewItemNode {
    private let cardNode = ASDisplayNode()
    private var backgroundNode: WallpaperBackgroundNode?
    private let backdrop = AyuGramBackdropView(scope: .conversation)
    private let containerNode = ASDisplayNode()
    private var messageNodes: [ListViewItemNode]?

    private let backPill = GlassBackgroundView()
    private let backIcon = UIImageView()
    private let titlePill = GlassBackgroundView()
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let avatarPill = GlassBackgroundView()
    private let avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 15.0))
    private var backIconTheme: PresentationTheme?

    private let editedSourceView = ContextControllerSourceView()
    private weak var editedContextNode: ContextExtractedContentContainingNode?
    private var item: AyuGramDeletedEditedPreviewItem?

    private let baseTimestamp = Int32(Date().timeIntervalSince1970)

    init() {
        super.init(layerBacked: false)
        self.cardNode.clipsToBounds = true
        self.cardNode.cornerRadius = 26.0
        self.containerNode.isUserInteractionEnabled = false
        self.containerNode.subnodeTransform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)
        self.addSubnode(self.cardNode)
        self.cardNode.view.addSubview(self.backdrop)
        self.cardNode.addSubnode(self.containerNode)

        self.backPill.isUserInteractionEnabled = false
        self.titlePill.isUserInteractionEnabled = false
        self.avatarPill.isUserInteractionEnabled = false
        self.avatarNode.isUserInteractionEnabled = false
        self.backIcon.contentMode = .center
        self.titleLabel.font = Font.semibold(15.0)
        self.titleLabel.textAlignment = .center
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.font = Font.regular(12.0)
        self.statusLabel.textAlignment = .center
        self.statusLabel.lineBreakMode = .byTruncatingTail

        self.cardNode.view.addSubview(self.editedSourceView)
        self.cardNode.view.addSubview(self.backPill)
        self.cardNode.view.addSubview(self.backIcon)
        self.cardNode.view.addSubview(self.titlePill)
        self.cardNode.view.addSubview(self.titleLabel)
        self.cardNode.view.addSubview(self.statusLabel)
        self.cardNode.view.addSubview(self.avatarPill)
        self.cardNode.addSubnode(self.avatarNode)

        self.backdrop.visibilityChanged = { [weak self] visible in
            self?.backgroundNode?.alpha = visible ? 0.0 : 1.0
        }
        self.editedSourceView.shouldBegin = { [weak self] _ in
            return self?.editedContextNode != nil
        }
        self.editedSourceView.activated = { [weak self] gesture, _ in
            self?.openMenu(gesture: gesture)
        }
    }

    private func openMenu(gesture: ContextGesture) {
        guard let item = self.item, let sourceNode = self.editedContextNode else {
            gesture.cancel()
            return
        }
        let presentationData = item.context.sharedContext.currentPresentationData.with { $0 }
        let openHistory = item.openHistory
        let records = self.makeHistoryRecords(presentationData: presentationData)
        let items: [ContextMenuItem] = [
            .action(ContextMenuActionItem(text: i18n("Ayu.History", presentationData.strings.baseLanguageCode), icon: { theme in
                return generateTintedImage(image: UIImage(systemName: "clock.arrow.circlepath"), color: theme.actionSheet.primaryTextColor)
            }, action: { _, complete in
                complete(.default)
                Queue.mainQueue().after(0.2) {
                    openHistory(records)
                }
            }))
        ]
        let controller = makeContextController(context: item.context, presentationData: presentationData, source: .extracted(AyuGramHistoryPreviewExtractedSource(sourceNode: sourceNode)), items: .single(ContextController.Items(content: .list(items))), gesture: gesture)
        item.presentInGlobalOverlay(controller)
    }

    private func makeHistoryRecords(presentationData: PresentationData) -> [AyuGramHistoryEntry] {
        let locale = presentationData.strings.baseLanguageCode
        let name = presentationData.strings.Appearance_PreviewReplyAuthor
        let editedTime = self.baseTimestamp - 60
        return [.preview(peerId: 1, messageId: 2, peerTitle: name, author: name, text: i18n("Ayu.Preview.EditedOriginal", locale), event: "edited", timestamp: editedTime + 20, messageTimestamp: editedTime, updatedText: i18n("Ayu.Preview.EditedText", locale))]
    }

    private func makeMessages(item: AyuGramDeletedEditedPreviewItem, presentationData: PresentationData) -> [EngineMessage] {
        let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1))
        let peer = TelegramUser(id: peerId, accessHash: nil, firstName: presentationData.strings.Appearance_PreviewReplyAuthor, lastName: "", username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
        var peers = EngineSimpleDictionary<EnginePeer.Id, EngineRawPeer>()
        peers[peerId] = peer
        let locale = presentationData.strings.baseLanguageCode
        let deletedTime = self.baseTimestamp - 120
        let editedTime = self.baseTimestamp - 60
        let deleted = EngineRawMessage(stableId: 1, stableVersion: 0, id: EngineMessage.Id(peerId: peerId, namespace: 0, id: 1), globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: deletedTime, flags: [.Incoming], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: peer, text: i18n("Ayu.Preview.DeletedText", locale), attributes: [AyuHistoryMessageAttribute(originalText: "", editedAt: nil, deletedAt: deletedTime + 30)], media: [], peers: peers, associatedMessages: EngineSimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        let edited = EngineRawMessage(stableId: 2, stableVersion: 0, id: EngineMessage.Id(peerId: peerId, namespace: 0, id: 2), globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: editedTime, flags: [.Incoming], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: peer, text: i18n("Ayu.Preview.EditedText", locale), attributes: [EditedMessageAttribute(date: editedTime + 20, isHidden: false)], media: [], peers: peers, associatedMessages: EngineSimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        return [EngineMessage(deleted), EngineMessage(edited)]
    }

    func update(_ item: AyuGramDeletedEditedPreviewItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        self.item = item
        let context = item.context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let theme = presentationData.theme
        let width = max(160.0, params.width - params.leftInset - params.rightInset - 32.0)

        let backgroundNode: WallpaperBackgroundNode
        if let current = self.backgroundNode {
            backgroundNode = current
        } else {
            backgroundNode = createWallpaperBackgroundNode(context: context, forChatDisplay: false)
            self.backgroundNode = backgroundNode
            self.cardNode.insertSubnode(backgroundNode, at: 0)
        }
        backgroundNode.update(wallpaper: presentationData.chatWallpaper, animated: false)
        backgroundNode.updateBubbleTheme(bubbleTheme: theme, bubbleCorners: presentationData.chatBubbleCorners)

        let itemParams = ListViewItemLayoutParams(width: width, leftInset: 0.0, rightInset: 0.0, availableHeight: params.availableHeight)
        var items: [ListViewItem] = []
        for message in self.makeMessages(item: item, presentationData: presentationData).reversed() {
            items.append(context.sharedContext.makeChatMessagePreviewItem(context: context, messages: [message], theme: theme, strings: presentationData.strings, wallpaper: presentationData.chatWallpaper, fontSize: presentationData.chatFontSize, chatBubbleCorners: presentationData.chatBubbleCorners, dateTimeFormat: presentationData.dateTimeFormat, nameOrder: presentationData.nameDisplayOrder, forcedResourceStatus: nil, tapMessage: nil, clickThroughMessage: nil, backgroundNode: backgroundNode, availableReactions: nil, accountPeer: nil, isCentered: false, isPreview: true, isStandalone: false, rank: nil, rankRole: nil, isGiftMessageComposerPreview: false, activateGiftMessageInput: nil))
        }

        var nodes: [ListViewItemNode] = []
        if let current = self.messageNodes, current.count == items.count {
            nodes = current
            for i in 0 ..< items.count {
                let itemNode = current[i]
                items[i].updateNode(async: { $0() }, node: {
                    return itemNode
                }, params: itemParams, neighbors: ListViewItemNeighbors(previous: i == 0 ? nil : items[i - 1].neighborDescriptor, next: i == items.count - 1 ? nil : items[i + 1].neighborDescriptor), animation: .None, completion: { layout, apply in
                    itemNode.contentSize = layout.contentSize
                    itemNode.insets = layout.insets
                    itemNode.frame = CGRect(origin: itemNode.frame.origin, size: layout.size)
                    itemNode.isUserInteractionEnabled = false
                    apply(ListViewItemApply())
                })
            }
        } else {
            if let current = self.messageNodes {
                for node in current {
                    node.removeFromSupernode()
                }
            }
            for i in 0 ..< items.count {
                var itemNode: ListViewItemNode?
                items[i].nodeConfiguredForParams(async: { $0() }, params: itemParams, synchronousLoads: false, neighbors: ListViewItemNeighbors(previous: i == 0 ? nil : items[i - 1].neighborDescriptor, next: i == items.count - 1 ? nil : items[i + 1].neighborDescriptor), completion: { node, apply in
                    itemNode = node
                    apply().1(ListViewItemApply())
                })
                if let itemNode {
                    itemNode.isUserInteractionEnabled = false
                    nodes.append(itemNode)
                }
            }
        }
        self.messageNodes = nodes

        var messagesHeight: CGFloat = 0.0
        for node in nodes {
            messagesHeight += node.frame.size.height
        }
        let bottomPadding: CGFloat = 8.0
        let cardSize = CGSize(width: width, height: ayuHistoryPreviewHeaderHeight + 4.0 + messagesHeight + bottomPadding)
        self.cardNode.frame = CGRect(origin: CGPoint(x: params.leftInset + 16.0, y: 12.0), size: cardSize)
        self.containerNode.frame = CGRect(origin: CGPoint(), size: cardSize)
        var topOffset: CGFloat = bottomPadding
        for node in nodes {
            if node.supernode == nil {
                self.containerNode.addSubnode(node)
            }
            node.updateFrame(CGRect(origin: CGPoint(x: 0.0, y: topOffset), size: node.frame.size), within: cardSize)
            topOffset += node.frame.size.height
        }

        backgroundNode.frame = CGRect(origin: CGPoint(), size: cardSize)
        backgroundNode.updateLayout(size: cardSize, displayMode: .aspectFill, transition: .immediate)
        self.backdrop.frame = CGRect(origin: CGPoint(), size: cardSize)
        self.backdrop.overlayColor = theme.chatList.backgroundColor
        self.backdrop.reload()
        backgroundNode.alpha = self.backdrop.isHidden ? 1.0 : 0.0

        self.layoutHeader(item: item, presentationData: presentationData, width: width)
        self.layoutEditedSource(nodes: nodes)

        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: cardSize.height + 24.0), insets: .zero)
    }

    private func layoutHeader(item: AyuGramDeletedEditedPreviewItem, presentationData: PresentationData, width: CGFloat) {
        let theme = presentationData.theme
        let isDark = theme.overallDarkAppearance
        let pillSize = ayuHistoryPreviewPillSize
        let pillY = floor((ayuHistoryPreviewHeaderHeight - pillSize) / 2.0)

        let backFrame = CGRect(x: ayuHistoryPreviewSideInset, y: pillY, width: pillSize, height: pillSize)
        self.backPill.frame = backFrame
        self.backPill.update(size: backFrame.size, cornerRadius: pillSize * 0.5, isDark: isDark, tintColor: .init(kind: .panel), isInteractive: false, transition: .immediate)
        if self.backIconTheme !== theme {
            self.backIconTheme = theme
            self.backIcon.image = ayuHistoryPreviewBackArrow(side: pillSize, color: theme.chat.inputPanel.panelControlColor)
        }
        self.backIcon.frame = backFrame

        let avatarGlassFrame = CGRect(x: width - ayuHistoryPreviewSideInset - pillSize, y: pillY, width: pillSize, height: pillSize)
        let avatarFrame = avatarGlassFrame.insetBy(dx: ayuHistoryPreviewAvatarInset, dy: ayuHistoryPreviewAvatarInset)
        self.avatarPill.frame = avatarGlassFrame
        self.avatarPill.update(size: avatarGlassFrame.size, cornerRadius: pillSize * 0.5, isDark: isDark, tintColor: .init(kind: .panel), isInteractive: false, transition: .immediate)
        self.avatarNode.frame = avatarFrame
        self.avatarNode.updateSize(size: avatarFrame.size)
        let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1))
        let peer = TelegramUser(id: peerId, accessHash: nil, firstName: presentationData.strings.Appearance_PreviewReplyAuthor, lastName: "", username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
        self.avatarNode.setPeer(context: item.context, theme: theme, peer: .user(peer), synchronousLoad: true, displayDimensions: avatarFrame.size)

        self.titleLabel.text = presentationData.strings.Appearance_PreviewReplyAuthor
        self.titleLabel.textColor = theme.rootController.navigationBar.primaryTextColor
        self.statusLabel.text = presentationData.strings.Presence_online
        self.statusLabel.textColor = theme.rootController.navigationBar.accentTextColor
        let maxTextWidth = max(1.0, width - 2.0 * (ayuHistoryPreviewSideInset + pillSize + 8.0) - 28.0)
        let titleSize = self.titleLabel.sizeThatFits(CGSize(width: maxTextWidth, height: 40.0))
        let statusSize = self.statusLabel.sizeThatFits(CGSize(width: maxTextWidth, height: 40.0))
        let textWidth = min(maxTextWidth, ceil(max(titleSize.width, statusSize.width)))
        let titleHeight = ceil(titleSize.height)
        let statusHeight = ceil(statusSize.height)
        let pillWidth = textWidth + 28.0
        let titlePillFrame = CGRect(x: floorToScreenPixels((width - pillWidth) / 2.0), y: pillY, width: pillWidth, height: pillSize)
        self.titlePill.frame = titlePillFrame
        self.titlePill.update(size: titlePillFrame.size, cornerRadius: pillSize * 0.5, isDark: isDark, tintColor: .init(kind: .panel), isInteractive: false, transition: .immediate)
        let textY = floor(titlePillFrame.midY - (titleHeight + statusHeight) / 2.0)
        self.titleLabel.frame = CGRect(x: titlePillFrame.minX + 14.0, y: textY, width: textWidth, height: titleHeight)
        self.statusLabel.frame = CGRect(x: titlePillFrame.minX + 14.0, y: textY + titleHeight, width: textWidth, height: statusHeight)
    }

    private func layoutEditedSource(nodes: [ListViewItemNode]) {
        guard let editedNode = nodes.first, let contextNode = ayuHistoryPreviewFindContextNode(editedNode) else {
            self.editedContextNode = nil
            self.editedSourceView.frame = CGRect()
            return
        }
        self.editedContextNode = contextNode
        let rect = contextNode.contentRect.isEmpty ? contextNode.bounds : contextNode.contentRect
        let frame = contextNode.view.convert(rect, to: self.cardNode.view)
        self.editedSourceView.frame = frame.isNull ? CGRect() : frame
        self.editedSourceView.targetNodeForActivationProgress = contextNode.contentNode
        self.editedSourceView.targetNodeForActivationProgressContentRect = rect
    }
}
