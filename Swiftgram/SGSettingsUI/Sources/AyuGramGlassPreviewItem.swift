import UIKit
import Display
import SwiftSignalKit
import ComponentFlow
import TelegramPresentationData
import ItemListUI
import SGSimpleSettings
import SGStrings
import GlassBackgroundComponent
import AccountContext
import WallpaperBackgroundNode

final class AyuGramGlassPreviewItem: ListViewItem, ItemListItem {
    let context: AccountContext
    let data: ItemListPresentationData
    let level: Int32
    let sectionId: ItemListSectionId
    var isAlwaysPlain: Bool { true }

    init(context: AccountContext, data: ItemListPresentationData, level: Int32, sectionId: ItemListSectionId) {
        self.context = context
        self.data = data
        self.level = level
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = AyuGramGlassPreviewNode()
            let layout = node.update(self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? AyuGramGlassPreviewNode else {
                return
            }
            completion(node.update(self, params: params), { _ in })
        }
    }
}

private final class AyuGramGlassPreviewBubble: UIView {
    let label = UILabel()
    let time = UILabel()
    let outgoing: Bool

    init(outgoing: Bool) {
        self.outgoing = outgoing
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
        self.layer.cornerRadius = 17
        self.layer.cornerCurve = .continuous
        self.label.font = ayuUIFont(15)
        self.label.numberOfLines = 0
        self.time.font = ayuUIFont(11)
        self.time.textAlignment = .right
        self.addSubview(self.label)
        self.addSubview(self.time)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(text: String, time: String, theme: PresentationTheme, maxWidth: CGFloat, maxLines: Int) -> CGSize {
        self.label.numberOfLines = maxLines
        self.label.lineBreakMode = .byTruncatingTail
        let colors = self.outgoing ? theme.chat.message.outgoing : theme.chat.message.incoming
        self.backgroundColor = colors.bubble.withWallpaper.fill.first ?? colors.bubble.withoutWallpaper.fill.first
        self.label.text = text
        self.label.textColor = colors.primaryTextColor
        self.time.text = time
        self.time.textColor = colors.secondaryTextColor
        let timeWidth = ceil(self.time.sizeThatFits(CGSize(width: 60, height: 20)).width)
        let textSize = self.label.sizeThatFits(CGSize(width: maxWidth - 24, height: .greatestFiniteMagnitude))
        let textWidth = ceil(textSize.width)
        let textHeight = ceil(textSize.height)
        let width = min(maxWidth, max(textWidth + 24, timeWidth + 24))
        self.label.frame = CGRect(x: 12, y: 8, width: width - 24, height: textHeight)
        self.time.frame = CGRect(x: width - 12 - timeWidth, y: textHeight + 9, width: timeWidth, height: 14)
        return CGSize(width: width, height: textHeight + 28)
    }
}

private final class AyuGramGlassPreviewNode: ListViewItemNode, UITextFieldDelegate {
    private let card = UIView()
    private let screen = UIView()
    private var backgroundNode: WallpaperBackgroundNode?
    private let backdrop = AyuGramBackdropView(scope: .conversation)
    private let scroll = UIScrollView()
    private let bubbles: [AyuGramGlassPreviewBubble] = [
        AyuGramGlassPreviewBubble(outgoing: false),
        AyuGramGlassPreviewBubble(outgoing: true),
        AyuGramGlassPreviewBubble(outgoing: false),
        AyuGramGlassPreviewBubble(outgoing: true)
    ]
    private let backGlass = GlassBackgroundView()
    private let titleGlass = GlassBackgroundView()
    private let avatarGlass = GlassBackgroundView()
    private let attachGlass = GlassBackgroundView()
    private let inputGlass = GlassBackgroundView()
    private let micGlass = GlassBackgroundView()
    private let backIcon = UIImageView()
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let avatarView = UIView()
    private let avatar = CAGradientLayer()
    private let avatarLabel = UILabel()
    private let attachIcon = UIImageView()
    private let inputField = UITextField()
    private let micIcon = UIImageView()
    private let scaleLabel = UILabel()
    private var accentColor: UIColor = .systemBlue
    private var secondaryColor: UIColor = .secondaryLabel

    init() {
        super.init(layerBacked: false)
        self.card.clipsToBounds = true
        self.card.layer.cornerRadius = 26
        self.card.layer.cornerCurve = .continuous
        self.view.addSubview(self.card)
        self.screen.clipsToBounds = true
        self.screen.layer.cornerRadius = 20
        self.screen.layer.cornerCurve = .continuous
        self.card.addSubview(self.screen)
        self.screen.addSubview(self.backdrop)
        self.backdrop.visibilityChanged = { [weak self] visible in
            self?.backgroundNode?.alpha = visible ? 0.0 : 1.0
        }
        self.scroll.alwaysBounceVertical = true
        self.scroll.showsVerticalScrollIndicator = false
        self.scroll.showsHorizontalScrollIndicator = false
        self.scroll.keyboardDismissMode = .onDrag
        self.scroll.contentInsetAdjustmentBehavior = .never
        self.screen.addSubview(self.scroll)
        for bubble in self.bubbles {
            self.scroll.addSubview(bubble)
        }
        for glass in [self.backGlass, self.titleGlass, self.avatarGlass, self.attachGlass, self.inputGlass, self.micGlass] {
            self.screen.addSubview(glass)
        }
        self.inputGlass.ayuReadabilityScrim = true
        self.backIcon.contentMode = .center
        self.backGlass.contentView.addSubview(self.backIcon)
        self.titleLabel.font = ayuUIFont(15, .semibold)
        self.titleLabel.textAlignment = .center
        self.titleLabel.text = "Ducky"
        self.statusLabel.font = ayuUIFont(11)
        self.statusLabel.textAlignment = .center
        self.titleGlass.contentView.addSubview(self.titleLabel)
        self.titleGlass.contentView.addSubview(self.statusLabel)
        self.avatar.startPoint = CGPoint(x: 0.5, y: 0.0)
        self.avatar.endPoint = CGPoint(x: 0.5, y: 1.0)
        self.avatar.colors = [UIColor(red: 1.0, green: 0.78, blue: 0.35, alpha: 1.0).cgColor, UIColor(red: 0.98, green: 0.5, blue: 0.2, alpha: 1.0).cgColor]
        self.avatarView.isUserInteractionEnabled = false
        self.avatarView.clipsToBounds = true
        self.avatarView.layer.addSublayer(self.avatar)
        self.avatarGlass.contentView.addSubview(self.avatarView)
        self.avatarLabel.text = "🦆"
        self.avatarLabel.font = ayuUIFont(20)
        self.avatarLabel.textAlignment = .center
        self.avatarGlass.contentView.addSubview(self.avatarLabel)
        self.attachIcon.contentMode = .center
        self.attachGlass.contentView.addSubview(self.attachIcon)
        self.inputField.font = ayuUIFont(15)
        self.inputField.returnKeyType = .send
        self.inputField.delegate = self
        self.inputField.addTarget(self, action: #selector(self.inputChanged), for: .editingChanged)
        self.inputGlass.contentView.addSubview(self.inputField)
        self.micIcon.contentMode = .center
        self.micGlass.contentView.addSubview(self.micIcon)
        self.micGlass.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.micTapped)))
        let inputTap = UITapGestureRecognizer(target: self, action: #selector(self.inputTapped))
        inputTap.cancelsTouchesInView = false
        self.inputGlass.addGestureRecognizer(inputTap)
        self.scaleLabel.font = ayuUIFont(12)
        self.scaleLabel.textAlignment = .center
        self.card.addSubview(self.scaleLabel)
    }

    @objc private func inputTapped() {
        self.inputField.becomeFirstResponder()
    }

    @objc private func inputChanged() {
        self.updateMicIcon()
    }

    @objc private func micTapped() {
        self.send()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        self.send()
        return false
    }

    private func send() {
        let text = (self.inputField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            self.inputField.resignFirstResponder()
            return
        }
        self.inputField.text = ""
        self.updateMicIcon()
        guard let bubble = self.bubbles.last, let theme = self.theme else {
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: Date())
        self.sent = (text, time)
        let bottom = bubble.frame.maxY
        let size = bubble.apply(text: text, time: time, theme: theme, maxWidth: self.bubbleMaxWidth, maxLines: 1)
        bubble.frame = CGRect(x: self.screen.bounds.width - 10 - size.width, y: bottom - size.height, width: size.width, height: size.height)
        bubble.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
            bubble.transform = .identity
        })
    }

    private var theme: PresentationTheme?
    private var sent: (String, String)?
    private var bubbleMaxWidth: CGFloat = 240

    private func updateMicIcon() {
        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        let hasText = !(self.inputField.text ?? "").isEmpty
        self.micIcon.image = UIImage(systemName: hasText ? "arrow.up" : "mic.fill", withConfiguration: symbol)?.withTintColor(hasText ? self.accentColor : self.secondaryColor, renderingMode: .alwaysOriginal)
    }

    func update(_ item: AyuGramGlassPreviewItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let theme = item.data.theme
        let strings = item.data.strings
        let presentationData = item.context.sharedContext.currentPresentationData.with { $0 }
        let locale = strings.baseLanguageCode
        let dark = theme.overallDarkAppearance
        let primary = theme.list.itemPrimaryTextColor
        let secondary = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        self.theme = theme
        self.accentColor = accent
        self.secondaryColor = secondary
        let width = max(200, params.width - params.leftInset - params.rightInset - 32)
        let screenInset: CGFloat = 10
        let screenWidth = width - screenInset * 2
        let side: CGFloat = 44
        let barInset: CGFloat = 10
        let bubbleGap: CGFloat = 6
        let contentTop = barInset + side + 10
        let contentBottomInset = barInset + side + 10

        let bubbleWidth = min(screenWidth - 20 - 36, 300)
        self.bubbleMaxWidth = bubbleWidth
        let texts: [(String, String)] = [
            (i18n("Ayu.GlassPreview.Text1", locale), "21:14"),
            (i18n("Ayu.GlassPreview.Text2", locale), "21:15"),
            (i18n("Ayu.GlassPreview.Text3", locale), "21:17"),
            (i18n("Ayu.GlassPreview.Text4", locale), "21:18")
        ]
        var bubbleSizes: [CGSize] = []
        for (index, bubble) in self.bubbles.enumerated() {
            if index == self.bubbles.count - 1, let sent = self.sent {
                bubbleSizes.append(bubble.apply(text: sent.0, time: sent.1, theme: theme, maxWidth: bubbleWidth, maxLines: 1))
            } else {
                bubbleSizes.append(bubble.apply(text: texts[index].0, time: texts[index].1, theme: theme, maxWidth: bubbleWidth, maxLines: 0))
            }
        }
        let contentHeight = bubbleSizes.reduce(0.0) { $0 + $1.height } + bubbleGap * CGFloat(max(0, bubbleSizes.count - 1))
        let screenHeight = max(260, ceil(contentTop + contentHeight + contentBottomInset))
        let cardHeight = screenInset + screenHeight + 34

        self.card.frame = CGRect(x: params.leftInset + 16, y: 12, width: width, height: cardHeight)
        self.card.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.screen.frame = CGRect(x: screenInset, y: screenInset, width: screenWidth, height: screenHeight)
        let screenSize = CGSize(width: screenWidth, height: screenHeight)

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
        self.backdrop.frame = CGRect(origin: CGPoint(), size: screenSize)
        self.backdrop.overlayColor = presentationData.theme.chatList.backgroundColor
        self.backdrop.reload()
        backgroundNode.alpha = self.backdrop.isHidden ? 1.0 : 0.0

        if self.scroll.frame.size != screenSize {
            self.scroll.frame = CGRect(origin: CGPoint(), size: screenSize)
            self.scroll.contentSize = screenSize
            self.scroll.contentOffset = CGPoint()
        }
        var bubbleY = screenHeight - contentBottomInset - contentHeight
        for (index, bubble) in self.bubbles.enumerated() {
            let size = bubbleSizes[index]
            let bubbleX = bubble.outgoing ? screenWidth - 10 - size.width : 10
            bubble.frame = CGRect(origin: CGPoint(x: bubbleX, y: floor(bubbleY)), size: size)
            bubbleY += size.height + bubbleGap
        }

        let transition: ComponentTransition = .immediate
        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

        let backFrame = CGRect(x: 10, y: barInset, width: side, height: side)
        self.backGlass.frame = backFrame
        self.backGlass.update(size: backFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: true, transition: transition)
        self.backIcon.image = UIImage(systemName: "chevron.left", withConfiguration: symbol)?.withTintColor(primary, renderingMode: .alwaysOriginal)
        self.backIcon.frame = CGRect(origin: CGPoint(), size: backFrame.size)

        let avatarFrame = CGRect(x: screenWidth - 10 - side, y: barInset, width: side, height: side)
        self.avatarGlass.frame = avatarFrame
        self.avatarGlass.update(size: avatarFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: true, transition: transition)
        self.avatarView.frame = CGRect(x: 4, y: 4, width: side - 8, height: side - 8)
        self.avatarView.layer.cornerRadius = (side - 8) * 0.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.avatar.frame = self.avatarView.bounds
        CATransaction.commit()
        self.avatarLabel.frame = self.avatarView.frame

        self.titleLabel.textColor = primary
        self.statusLabel.text = strings.Presence_online
        self.statusLabel.textColor = accent
        let titleWidth = min(screenWidth - (side + 20) * 2, max(110, ceil(self.titleLabel.sizeThatFits(CGSize(width: 300, height: 20)).width) + 36))
        let titleFrame = CGRect(x: floor((screenWidth - titleWidth) * 0.5), y: barInset, width: titleWidth, height: side)
        self.titleGlass.frame = titleFrame
        self.titleGlass.update(size: titleFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: true, transition: transition)
        self.titleLabel.frame = CGRect(x: 8, y: 5, width: titleWidth - 16, height: 19)
        self.statusLabel.frame = CGRect(x: 8, y: 24, width: titleWidth - 16, height: 14)

        let bottomY = screenHeight - barInset - side
        let attachFrame = CGRect(x: 10, y: bottomY, width: side, height: side)
        self.attachGlass.frame = attachFrame
        self.attachGlass.update(size: attachFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: true, transition: transition)
        self.attachIcon.image = UIImage(systemName: "paperclip", withConfiguration: symbol)?.withTintColor(secondary, renderingMode: .alwaysOriginal)
        self.attachIcon.frame = CGRect(origin: CGPoint(), size: attachFrame.size)

        let micFrame = CGRect(x: screenWidth - 10 - side, y: bottomY, width: side, height: side)
        self.micGlass.frame = micFrame
        self.micGlass.update(size: micFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: true, transition: transition)
        self.updateMicIcon()
        self.micIcon.frame = CGRect(origin: CGPoint(), size: micFrame.size)

        let inputFrame = CGRect(x: attachFrame.maxX + 8, y: bottomY, width: micFrame.minX - 8 - attachFrame.maxX - 8, height: side)
        self.inputGlass.frame = inputFrame
        self.inputGlass.update(size: inputFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.inputField.attributedPlaceholder = NSAttributedString(string: strings.Conversation_InputTextPlaceholder, attributes: [.foregroundColor: secondary, .font: ayuUIFont(15)])
        self.inputField.textColor = primary
        self.inputField.tintColor = accent
        self.inputField.keyboardAppearance = dark ? .dark : .light
        self.inputField.frame = CGRect(x: 16, y: 0, width: inputFrame.width - 32, height: side)

        self.scaleLabel.text = i18n("Ayu.GlassPreview.Caption", locale) + " · " + String(item.level) + "%"
        self.scaleLabel.textColor = secondary
        self.scaleLabel.frame = CGRect(x: 16, y: screenInset + screenHeight + 8, width: width - 32, height: 18)

        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: cardHeight + 24), insets: .zero)
    }
}
