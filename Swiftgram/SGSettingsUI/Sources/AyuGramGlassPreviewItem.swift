import UIKit
import Display
import SwiftSignalKit
import ComponentFlow
import TelegramPresentationData
import ItemListUI
import SGSimpleSettings
import SGStrings
import GlassBackgroundComponent

final class AyuGramGlassPreviewItem: ListViewItem, ItemListItem {
    let data: ItemListPresentationData
    let level: Int32
    let sectionId: ItemListSectionId
    var isAlwaysPlain: Bool { true }

    init(data: ItemListPresentationData, level: Int32, sectionId: ItemListSectionId) {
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

    func apply(text: String, time: String, theme: PresentationTheme, maxWidth: CGFloat) -> CGSize {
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

private final class AyuGramGlassPreviewNode: ListViewItemNode {
    private let card = UIView()
    private let screen = UIView()
    private let wallpaper = CAGradientLayer()
    private let pattern = CAShapeLayer()
    private let photo = CAGradientLayer()
    private let photoLabel = UILabel()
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
    private let inputLabel = UILabel()
    private let micIcon = UIImageView()
    private let scaleLabel = UILabel()

    init() {
        super.init(layerBacked: false)
        self.card.isUserInteractionEnabled = false
        self.card.clipsToBounds = true
        self.card.layer.cornerRadius = 26
        self.card.layer.cornerCurve = .continuous
        self.view.addSubview(self.card)
        self.screen.clipsToBounds = true
        self.screen.layer.cornerRadius = 20
        self.screen.layer.cornerCurve = .continuous
        self.card.addSubview(self.screen)
        self.wallpaper.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.wallpaper.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.screen.layer.addSublayer(self.wallpaper)
        self.pattern.fillColor = nil
        self.pattern.lineWidth = 6
        self.screen.layer.addSublayer(self.pattern)
        self.photo.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.photo.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.photo.cornerRadius = 17
        self.photo.cornerCurve = .continuous
        self.screen.layer.addSublayer(self.photo)
        self.photoLabel.font = ayuUIFont(40)
        self.photoLabel.textAlignment = .center
        self.photoLabel.text = "🌅"
        self.screen.addSubview(self.photoLabel)
        for bubble in self.bubbles {
            self.screen.addSubview(bubble)
        }
        for glass in [self.backGlass, self.titleGlass, self.avatarGlass, self.attachGlass, self.inputGlass, self.micGlass] {
            glass.isUserInteractionEnabled = false
            self.screen.addSubview(glass)
        }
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
        self.avatarView.clipsToBounds = true
        self.avatarView.layer.addSublayer(self.avatar)
        self.avatarGlass.contentView.addSubview(self.avatarView)
        self.avatarLabel.text = "🦆"
        self.avatarLabel.font = ayuUIFont(20)
        self.avatarLabel.textAlignment = .center
        self.avatarGlass.contentView.addSubview(self.avatarLabel)
        self.attachIcon.contentMode = .center
        self.attachGlass.contentView.addSubview(self.attachIcon)
        self.inputLabel.font = ayuUIFont(15)
        self.inputGlass.contentView.addSubview(self.inputLabel)
        self.micIcon.contentMode = .center
        self.micGlass.contentView.addSubview(self.micIcon)
        self.scaleLabel.font = ayuUIFont(12)
        self.scaleLabel.textAlignment = .center
        self.card.addSubview(self.scaleLabel)
    }

    private static func wallpaperColors(accent: UIColor, dark: Bool) -> [CGColor] {
        var hue: CGFloat = 0.0
        var saturation: CGFloat = 0.0
        var brightness: CGFloat = 0.0
        var alpha: CGFloat = 0.0
        if !accent.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) {
            hue = 0.6
        }
        let shift: (CGFloat) -> CGFloat = { value in
            let result = value.truncatingRemainder(dividingBy: 1.0)
            return result < 0.0 ? result + 1.0 : result
        }
        let level: CGFloat = dark ? 0.62 : 0.95
        return [
            UIColor(hue: shift(hue - 0.12), saturation: 0.7, brightness: level, alpha: 1.0).cgColor,
            UIColor(hue: shift(hue), saturation: 0.75, brightness: level * 0.92, alpha: 1.0).cgColor,
            UIColor(hue: shift(hue + 0.18), saturation: 0.65, brightness: level, alpha: 1.0).cgColor,
            UIColor(hue: shift(hue + 0.42), saturation: 0.6, brightness: level * 0.95, alpha: 1.0).cgColor
        ]
    }

    func update(_ item: AyuGramGlassPreviewItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let theme = item.data.theme
        let strings = item.data.strings
        let locale = strings.baseLanguageCode
        let dark = theme.overallDarkAppearance
        let primary = theme.list.itemPrimaryTextColor
        let secondary = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        let width = max(200, params.width - params.leftInset - params.rightInset - 32)
        let screenInset: CGFloat = 10
        let screenWidth = width - screenInset * 2
        let screenHeight: CGFloat = 292
        let cardHeight = screenInset + screenHeight + 34

        self.card.frame = CGRect(x: params.leftInset + 16, y: 12, width: width, height: cardHeight)
        self.card.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.screen.frame = CGRect(x: screenInset, y: screenInset, width: screenWidth, height: screenHeight)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.wallpaper.frame = self.screen.bounds
        self.wallpaper.colors = AyuGramGlassPreviewNode.wallpaperColors(accent: accent, dark: dark)
        self.pattern.frame = self.screen.bounds
        self.pattern.strokeColor = UIColor(white: 1.0, alpha: dark ? 0.12 : 0.22).cgColor
        let stripes = UIBezierPath()
        var x: CGFloat = -screenHeight
        while x < screenWidth + screenHeight {
            stripes.move(to: CGPoint(x: x, y: 0.0))
            stripes.addLine(to: CGPoint(x: x + screenHeight, y: screenHeight))
            x += 22
        }
        self.pattern.path = stripes.cgPath
        CATransaction.commit()

        let bubbleWidth = min(screenWidth * 0.78, 300)
        let texts: [(String, String)] = [
            (i18n("Ayu.GlassPreview.Text1", locale), "21:14"),
            (i18n("Ayu.GlassPreview.Text2", locale), "21:15"),
            (i18n("Ayu.GlassPreview.Text3", locale), "21:17"),
            (i18n("Ayu.GlassPreview.Text4", locale), "21:18")
        ]
        let firstSize = self.bubbles[0].apply(text: texts[0].0, time: texts[0].1, theme: theme, maxWidth: bubbleWidth)
        self.bubbles[0].frame = CGRect(origin: CGPoint(x: 10, y: 22), size: firstSize)
        let photoFrame = CGRect(x: screenWidth - 10 - min(190, screenWidth * 0.55), y: self.bubbles[0].frame.maxY + 8, width: min(190, screenWidth * 0.55), height: 96)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.photo.frame = photoFrame
        self.photo.colors = [UIColor(red: 1.0, green: 0.62, blue: 0.3, alpha: 1.0).cgColor, UIColor(red: 0.95, green: 0.3, blue: 0.5, alpha: 1.0).cgColor, UIColor(red: 0.35, green: 0.3, blue: 0.85, alpha: 1.0).cgColor]
        CATransaction.commit()
        self.photoLabel.frame = photoFrame
        let secondSize = self.bubbles[1].apply(text: texts[1].0, time: texts[1].1, theme: theme, maxWidth: bubbleWidth)
        self.bubbles[1].frame = CGRect(origin: CGPoint(x: screenWidth - 10 - secondSize.width, y: photoFrame.maxY + 8), size: secondSize)
        let fourthSize = self.bubbles[3].apply(text: texts[3].0, time: texts[3].1, theme: theme, maxWidth: bubbleWidth)
        self.bubbles[3].frame = CGRect(origin: CGPoint(x: screenWidth - 10 - fourthSize.width, y: screenHeight - fourthSize.height - 6), size: fourthSize)
        let thirdSize = self.bubbles[2].apply(text: texts[2].0, time: texts[2].1, theme: theme, maxWidth: bubbleWidth)
        self.bubbles[2].frame = CGRect(origin: CGPoint(x: 10, y: self.bubbles[3].frame.minY - thirdSize.height - 8), size: thirdSize)

        let transition: ComponentTransition = .immediate
        let side: CGFloat = 44
        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

        let backFrame = CGRect(x: 10, y: 10, width: side, height: side)
        self.backGlass.frame = backFrame
        self.backGlass.update(size: backFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.backIcon.image = UIImage(systemName: "chevron.left", withConfiguration: symbol)?.withTintColor(primary, renderingMode: .alwaysOriginal)
        self.backIcon.frame = CGRect(origin: CGPoint(), size: backFrame.size)

        let avatarFrame = CGRect(x: screenWidth - 10 - side, y: 10, width: side, height: side)
        self.avatarGlass.frame = avatarFrame
        self.avatarGlass.update(size: avatarFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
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
        let titleFrame = CGRect(x: floor((screenWidth - titleWidth) * 0.5), y: 10, width: titleWidth, height: side)
        self.titleGlass.frame = titleFrame
        self.titleGlass.update(size: titleFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.titleLabel.frame = CGRect(x: 8, y: 5, width: titleWidth - 16, height: 19)
        self.statusLabel.frame = CGRect(x: 8, y: 24, width: titleWidth - 16, height: 14)

        let bottomY = screenHeight - 10 - side
        let attachFrame = CGRect(x: 10, y: bottomY, width: side, height: side)
        self.attachGlass.frame = attachFrame
        self.attachGlass.update(size: attachFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.attachIcon.image = UIImage(systemName: "paperclip", withConfiguration: symbol)?.withTintColor(secondary, renderingMode: .alwaysOriginal)
        self.attachIcon.frame = CGRect(origin: CGPoint(), size: attachFrame.size)

        let micFrame = CGRect(x: screenWidth - 10 - side, y: bottomY, width: side, height: side)
        self.micGlass.frame = micFrame
        self.micGlass.update(size: micFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.micIcon.image = UIImage(systemName: "mic.fill", withConfiguration: symbol)?.withTintColor(secondary, renderingMode: .alwaysOriginal)
        self.micIcon.frame = CGRect(origin: CGPoint(), size: micFrame.size)

        let inputFrame = CGRect(x: attachFrame.maxX + 8, y: bottomY, width: micFrame.minX - 8 - attachFrame.maxX - 8, height: side)
        self.inputGlass.frame = inputFrame
        self.inputGlass.update(size: inputFrame.size, cornerRadius: side * 0.5, isDark: dark, tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        self.inputLabel.text = strings.Conversation_InputTextPlaceholder
        self.inputLabel.textColor = secondary
        self.inputLabel.frame = CGRect(x: 16, y: 0, width: inputFrame.width - 32, height: side)

        self.scaleLabel.text = i18n("Ayu.GlassPreview.Caption", locale) + " · " + String(item.level) + "%"
        self.scaleLabel.textColor = secondary
        self.scaleLabel.frame = CGRect(x: 16, y: screenInset + screenHeight + 8, width: width - 32, height: 18)

        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: cardHeight + 24), insets: .zero)
    }
}
