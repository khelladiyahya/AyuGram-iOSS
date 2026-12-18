import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import SGSimpleSettings
import SGStrings
import CoreList

struct AyuProfileStickerSource: Equatable {
    let url: URL?
    let isVideo: Bool
    let aspect: CGFloat
}

struct AyuProfileDesignInfo: Equatable {
    let layout: [String: AyuGramProfileLayoutItem]
    let designing: Bool
    let avatarScale: CGFloat
    let titleScale: CGFloat
    let stickers: [String: AyuProfileStickerSource]
    var viewerRevision: Int = 0

    var isEmpty: Bool {
        return !self.designing && self.layout.isEmpty && self.avatarScale == 1.0 && self.titleScale == 1.0 && self.stickers.isEmpty
    }

    func stickerGeometry(_ slot: String, source: AyuProfileStickerSource, width: CGFloat) -> AyuProfileStickerGeometry {
        let item = self.layout[slot] ?? .identity
        return AyuProfileStickerGeometry(
            pageWidth: width,
            aspect: source.aspect,
            offset: CGPoint(x: CGFloat(item.x), y: CGFloat(item.y)),
            scale: CGFloat(item.scale),
            alpha: CGFloat(item.alpha),
            hidden: item.hidden,
            designing: self.designing,
            cornerRadius: CGFloat(item.cornerRadius ?? AyuGramProfileLayoutItem.defaultCornerRadius)
        )
    }
}

final class AyuProfileDesignerShieldView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if self.isHidden || !self.isUserInteractionEnabled {
            return nil
        }
        return self.bounds.contains(point) ? self : nil
    }
}

private final class AyuWeakView {
    weak var view: UIView?

    init(_ view: UIView) {
        self.view = view
    }
}

private enum AyuProfileDesignerPanMode {
    case move
    case resize
    case scroll
}

final class AyuProfileDesignerContext: NSObject, UIGestureRecognizerDelegate {
    weak var core: ProfilePageCore?
    var info: AyuProfileDesignInfo?
    var frames: [String: CGRect] = [:]
    var recognizers: [UIGestureRecognizer] = []
    var shield: AyuProfileDesignerShieldView?
    var outline: CAShapeLayer?
    var handle: CAShapeLayer?
    var savedScrollEnabled: Bool?
    var effectsPaused = false
    var fastPassScheduled = false
    var observer: NSObjectProtocol?
    var opacity: [ObjectIdentifier: (base: Float, applied: Float)] = [:]
    var stickerViews: [String: AyuGramProfileMediaView] = [:]
    fileprivate var transformedCards: [ObjectIdentifier: AyuWeakView] = [:]
    var serverText: String?
    var serverPresence: EnginePeer.Presence?
    var serverPresenceReceivedAt: Date?
    var serverPresenceInFlight = false
    var serverPresenceTimer: SwiftSignalKit.Timer?
    let serverPresenceDisposable = MetaDisposable()
    var lastLayoutWidth: CGFloat = 0.0
    var lastHeaderSignature: String?
    var contentBottomBeforeStickers: CGFloat = 0.0
    var lastContentBottom: CGFloat = 0.0
    private var panMode: AyuProfileDesignerPanMode = .move
    private var panStartItem: AyuGramProfileLayoutItem?
    private var panStartKey: String?
    private var panStartWidth: CGFloat = 0.0
    private var panStartPoint = CGPoint()
    private var panStartCenter = CGPoint()
    private var panStartOffset: CGFloat = 0.0
    private var pinchStartItem: AyuGramProfileLayoutItem?
    private var pinchStartKey: String?

    var isAdjustingSticker: Bool {
        return self.info?.designing == true && (self.panStartKey ?? self.pinchStartKey).map(AyuGramProfileDesigner.isSticker) == true
    }

    static let cardKeys: [String] = ["nowplaying", "channel", "info", "sections"]
    static let hitOrder: [String] = AyuGramProfileLayoutItem.stickerSlots.reversed() + ["server", "balance", "status", "title", "music", "buttons", "avatar", "nowplaying", "channel", "info", "sections", "bubbles"]
    static let handleRadius: CGFloat = 11.0

    deinit {
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
        self.serverPresenceDisposable.dispose()
        self.serverPresenceTimer?.invalidate()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        let ownsFirst = self.recognizers.contains(where: { $0 === gestureRecognizer })
        let ownsSecond = self.recognizers.contains(where: { $0 === otherGestureRecognizer })
        return ownsFirst && ownsSecond
    }

    func handleCenter() -> CGPoint? {
        guard let selected = AyuGramProfileDesigner.shared.selected, let frame = self.frames[selected] else {
            return nil
        }
        let rect = frame.insetBy(dx: -6.0, dy: -6.0)
        return CGPoint(x: rect.maxX, y: rect.maxY)
    }

    @objc func tapped(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view, self.info?.designing == true else {
            return
        }
        AyuGramProfileDesigner.shared.selected = self.hit(recognizer.location(in: view))
    }

    @objc func panned(_ recognizer: UIPanGestureRecognizer) {
        guard let view = recognizer.view, self.info?.designing == true, let core = self.core else {
            return
        }
        let width = core.pageScroller.bounds.width
        guard width > 0.0 else {
            return
        }
        let designer = AyuGramProfileDesigner.shared
        switch recognizer.state {
        case .began:
            let point = recognizer.location(in: view)
            self.panStartPoint = point
            self.panStartWidth = width
            var target: String?
            if let center = self.handleCenter(), hypot(point.x - center.x, point.y - center.y) <= 30.0, let selected = designer.selected {
                self.panMode = .resize
                target = selected
            } else if let selected = designer.selected, let frame = self.frames[selected], frame.insetBy(dx: -24.0, dy: -24.0).contains(point) {
                self.panMode = .move
                target = selected
            } else if let pinchKey = self.pinchStartKey {
                self.panMode = .move
                target = pinchKey
            } else {
                self.panMode = .scroll
                core.pageScroller.haltMotion()
                self.panStartOffset = core.pageScroller.offset
            }
            self.panStartKey = target
            self.panStartItem = target.map { designer.item($0) }
            if let target, let frame = self.frames[target] {
                self.panStartCenter = CGPoint(x: frame.midX, y: frame.midY)
            }
        case .changed:
            let translation = recognizer.translation(in: view)
            switch self.panMode {
            case .scroll:
                let offset = max(0.0, min(core.pageScroller.maxOffset, self.panStartOffset - translation.y))
                if abs(offset - core.pageScroller.offset) > 0.1 {
                    core.pageScroller.setOffset(offset)
                }
            case .move:
                guard let key = self.panStartKey, let start = self.panStartItem else {
                    return
                }
                let referenceWidth = self.panStartWidth > 0.0 ? self.panStartWidth : width
                designer.update(key) { item in
                    item.x = start.x + Double(translation.x / referenceWidth)
                    item.y = start.y + Double(translation.y / referenceWidth)
                }
            case .resize:
                guard let key = self.panStartKey, let start = self.panStartItem else {
                    return
                }
                let point = recognizer.location(in: view)
                let initial = max(12.0, hypot(self.panStartPoint.x - self.panStartCenter.x, self.panStartPoint.y - self.panStartCenter.y))
                let current = hypot(point.x - self.panStartCenter.x, point.y - self.panStartCenter.y)
                designer.update(key) { item in
                    item.scale = start.scale * Double(current / initial)
                }
            }
        case .ended, .cancelled, .failed:
            let mode = self.panMode
            self.panStartKey = nil
            self.panStartItem = nil
            self.panStartWidth = 0.0
            self.panMode = .move
            if mode != .scroll {
                core.pageMotion.inputsChanged()
            } else if recognizer.state == .ended {
                let velocity = -recognizer.velocity(in: view).y
                let offset = core.pageScroller.offset
                if abs(velocity) > 50.0 && !(velocity < 0.0 && offset <= 0.0) && !(velocity > 0.0 && offset >= core.pageScroller.maxOffset) {
                    core.pageScroller.play(.deceleration(velocity: velocity))
                }
            }
        default:
            break
        }
    }

    @objc func pinched(_ recognizer: UIPinchGestureRecognizer) {
        guard let view = recognizer.view, self.info?.designing == true else {
            return
        }
        let designer = AyuGramProfileDesigner.shared
        switch recognizer.state {
        case .began:
            var target = self.panStartKey ?? designer.selected
            if target == nil {
                target = self.hit(recognizer.location(in: view))
                designer.selected = target
            }
            self.pinchStartKey = target
            self.pinchStartItem = target.map { designer.item($0) }
        case .changed:
            guard let key = self.pinchStartKey ?? designer.selected, let start = self.pinchStartItem else {
                return
            }
            let scale = Double(recognizer.scale)
            designer.update(key) { item in
                item.scale = start.scale * scale
            }
        case .ended, .cancelled, .failed:
            self.pinchStartKey = nil
            self.pinchStartItem = nil
            self.core?.pageMotion.inputsChanged()
        default:
            break
        }
    }

    func hit(_ point: CGPoint) -> String? {
        if let selected = AyuGramProfileDesigner.shared.selected, let frame = self.frames[selected] {
            let inset: CGFloat = AyuProfileDesignerContext.cardKeys.contains(selected) ? 0.0 : -12.0
            if frame.insetBy(dx: inset, dy: inset).contains(point) {
                return selected
            }
        }
        for key in AyuProfileDesignerContext.hitOrder {
            guard let frame = self.frames[key] else {
                continue
            }
            let inset: CGFloat = AyuProfileDesignerContext.cardKeys.contains(key) ? 0.0 : -12.0
            if frame.insetBy(dx: inset, dy: inset).contains(point) {
                return key
            }
        }
        return nil
    }
}

extension ProfilePageCore {
    func ayuRefreshDesignInfo() {
        let designer = self.ayuDesigner
        if designer.observer == nil {
            designer.observer = NotificationCenter.default.addObserver(forName: AyuGramProfileDesigner.didChange, object: nil, queue: .main, using: { [weak self] _ in
                guard let self else {
                    return
                }
                let previous = self.ayuDesigner.info
                self.ayuRefreshDesignInfo()
                let current = self.ayuDesigner.info
                if previous?.designing == true || current?.designing == true {
                    if previous?.designing != current?.designing || previous?.viewerRevision != current?.viewerRevision {
                        self.ayuDesigner.lastHeaderSignature = nil
                    }
                    self.ayuScheduleDesignerFastPass()
                } else if previous != nil || current != nil {
                    self.pageMotion.inputsChanged()
                }
            })
        }
        let info = self.controller?.ayuDesignInfo()
        designer.info = (info?.isEmpty ?? true) ? nil : info
        let isDesigning = designer.info?.designing == true
        self.ayuUpdateDesignerEffectsPaused(isDesigning)
        if !isDesigning {
            self.ayuRemoveDesignerGestures()
        }
    }

    func ayuDesignFactor(scroll: CGFloat, expand: CGFloat) -> CGFloat {
        if self.isEditing {
            return 0.0
        }
        let collapse: CGFloat
        if self.collapsedScroll > 1.0 {
            collapse = max(0.0, min(1.0, scroll / self.collapsedScroll))
        } else {
            collapse = scroll > 0.5 ? 1.0 : 0.0
        }
        return (1.0 - collapse) * (1.0 - max(0.0, min(1.0, expand)))
    }

    func ayuDesignPose(_ key: String, factor: CGFloat) -> ProfileHeaderView.AyuDesignPose {
        guard let info = self.ayuDesigner.info else {
            return .identity
        }
        let item = info.layout[key] ?? .identity
        let width = self.pageScroller.bounds.width
        var target: CGFloat = item.hidden ? 0.0 : CGFloat(item.alpha)
        if info.designing && item.hidden {
            target = 0.25
        }
        var scale = 1.0 + (CGFloat(item.scale) - 1.0) * factor
        if key == "title" {
            scale *= 1.0 + (info.titleScale - 1.0) * factor
        }
        return ProfileHeaderView.AyuDesignPose(offset: CGPoint(x: CGFloat(item.x) * width * factor, y: CGFloat(item.y) * width * factor), scale: scale, alpha: max(0.0, 1.0 + (target - 1.0) * factor))
    }

    func ayuHeaderDesignPoses(factor: CGFloat) -> [String: ProfileHeaderView.AyuDesignPose] {
        guard self.ayuDesigner.info != nil else {
            return [:]
        }
        var result: [String: ProfileHeaderView.AyuDesignPose] = [:]
        for key in ["avatar", "title", "status", "server"] {
            let pose = self.ayuDesignPose(key, factor: factor)
            if pose != .identity {
                result[key] = pose
            }
        }
        self.headerView.ayuFitDesignText(&result, factor: factor, expanded: { self.ayuDesignPose($0, factor: 1.0) })
        return result
    }

    private func ayuDesignSetAlpha(_ layer: CALayer, _ value: CGFloat) {
        let designer = self.ayuDesigner
        let key = ObjectIdentifier(layer)
        let current = layer.opacity
        var base = current
        if let entry = designer.opacity[key], abs(entry.applied - current) < 0.001 {
            base = entry.base
        } else if current < 0.001 {
            base = 1.0
        }
        if value >= 0.999 {
            if designer.opacity.removeValue(forKey: key) != nil {
                layer.opacity = base
            }
            return
        }
        let applied = base * Float(max(0.0, value))
        layer.opacity = applied
        designer.opacity[key] = (base, applied)
    }

    private func ayuDesignTransform(_ pose: ProfileHeaderView.AyuDesignPose, pivot: CGPoint) -> CATransform3D {
        if pose.offset == CGPoint() && pose.scale == 1.0 {
            return CATransform3DIdentity
        }
        var transform = CATransform3DMakeTranslation(pose.offset.x + pivot.x, pose.offset.y + pivot.y, 0.0)
        transform = CATransform3DScale(transform, pose.scale, pose.scale, 1.0)
        transform = CATransform3DTranslate(transform, -pivot.x, -pivot.y, 0.0)
        return transform
    }

    private func ayuDesignApply(_ view: UIView, pose: ProfileHeaderView.AyuDesignPose, pivot: CGPoint = CGPoint()) {
        let transform = self.ayuDesignTransform(pose, pivot: pivot)
        if !CATransform3DEqualToTransform(view.layer.sublayerTransform, transform) {
            view.layer.sublayerTransform = transform
        }
        self.ayuDesignSetAlpha(view.layer, pose.alpha)
    }

    private func ayuDesignApplyView(_ view: UIView, pose: ProfileHeaderView.AyuDesignPose) {
        if !CATransform3DIsIdentity(view.layer.sublayerTransform) {
            view.layer.sublayerTransform = CATransform3DIdentity
        }
        let transform = pose.transform
        if view.transform != transform {
            view.transform = transform
        }
        self.ayuDesignSetAlpha(view.layer, pose.alpha)
    }

    func ayuOrbitContainerScale(_ container: UIView) -> CGFloat {
        let t = container.layer.sublayerTransform
        if CATransform3DIsIdentity(t) {
            return 1.0
        }
        return max(0.001, hypot(t.m11, t.m12))
    }

    func ayuOrbitContainerPoint(_ point: CGPoint, from view: UIView, container: UIView) -> CGPoint {
        let local = view.convert(point, to: container)
        let t = container.layer.sublayerTransform
        if CATransform3DIsIdentity(t) {
            return local
        }
        let affine = CATransform3DGetAffineTransform(t)
        let inverted = affine.inverted()
        let mid = CGPoint(x: container.bounds.midX, y: container.bounds.midY)
        let shifted = CGPoint(x: local.x - mid.x, y: local.y - mid.y).applying(inverted)
        return CGPoint(x: shifted.x + mid.x, y: shifted.y + mid.y)
    }

    private func ayuUpdateDesignerEffectsPaused(_ paused: Bool) {
        let designer = self.ayuDesigner
        if designer.effectsPaused == paused {
            return
        }
        designer.effectsPaused = paused
        if paused {
            self.giftOrbits?.isPageVisible = false
            self.musicPulse?.setActive(false)
            self.host?.pageCoreSetDesignerPaused(true)
            designer.serverPresenceTimer?.invalidate()
            designer.serverPresenceTimer = nil
        } else {
            self.giftOrbits?.isPageVisible = self.giftOrbitsVisible
            self.musicPulse?.setActive(self.giftOrbitsVisible)
            if self.giftOrbitsVisible {
                self.wakeMusicTicker()
            }
            self.host?.pageCoreSetDesignerPaused(false)
            self.ayuUpdateServerPresence()
        }
    }

    func ayuContentBottomWithStickers(_ minimum: CGFloat, width: CGFloat) -> CGFloat {
        let designer = self.ayuDesigner
        designer.contentBottomBeforeStickers = minimum
        let bottom = self.ayuStickerBottom(width: width)
        if let info = designer.info, info.designing {
            designer.lastHeaderSignature = self.ayuHeaderLayoutSignature(info)
            designer.lastContentBottom = bottom
        }
        return bottom
    }

    private func ayuStickerBottom(width: CGFloat) -> CGFloat {
        var bottom = self.ayuDesigner.contentBottomBeforeStickers
        guard !self.isEditing, !self.isSearching, width > 1.0, let info = self.ayuDesigner.info, !info.stickers.isEmpty else {
            return bottom
        }
        for slot in AyuGramProfileLayoutItem.stickerSlots {
            if let source = info.stickers[slot] {
                let geometry = info.stickerGeometry(slot, source: source, width: width)
                let shift = self.ayuStickerShift(geometry)
                bottom = geometry.extendingContentBottom(bottom - shift) + shift
            }
        }
        return bottom
    }

    private func ayuStickerShift(_ geometry: AyuProfileStickerGeometry) -> CGFloat {
        guard let info = self.ayuDesigner.info, let card = self.host?.pageCoreAyuDesignCards["info"] as? ProfileInfoCardView else {
            return 0.0
        }
        var shift: CGFloat = 0.0
        if !info.designing, let expansion = card.ayuExpansion {
            let top = card.convert(CGPoint(x: 0.0, y: expansion.top), to: self.pageContentView).y
            if geometry.center.y > top {
                shift += expansion.extra
            }
        }
        let stickerTop = geometry.center.y - geometry.bounds.height / 2.0
        for row in card.ayuViewerRows {
            let top = card.convert(CGPoint(x: 0.0, y: row.top), to: self.pageContentView).y
            if top <= stickerTop + shift + 0.5 {
                shift += row.height
            }
        }
        return shift
    }

    private func ayuScheduleDesignerFastPass() {
        let designer = self.ayuDesigner
        if designer.fastPassScheduled {
            return
        }
        designer.fastPassScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            self.ayuDesigner.fastPassScheduled = false
            guard let info = self.ayuDesigner.info, info.designing else {
                self.host?.pageCoreNeedsUpdate(transition: .immediate)
                return
            }
            let currentWidth = self.pageScroller.bounds.width
            if self.ayuDesigner.lastLayoutWidth > 0.0 && abs(currentWidth - self.ayuDesigner.lastLayoutWidth) > 0.5 {
                self.ayuDesigner.lastLayoutWidth = currentWidth
                self.host?.pageCoreNeedsUpdate(transition: .immediate)
                return
            }
            if self.ayuHeaderLayoutSignature(info) != self.ayuDesigner.lastHeaderSignature || self.ayuStickerBottom(width: currentWidth) != self.ayuDesigner.lastContentBottom {
                self.host?.pageCoreNeedsUpdate(transition: .immediate)
            }
            if abs(self.pageScroller.offset) > 0.01 || self.pageMotion.state.expand > 0.01 {
                self.pageMotion.inputsChanged()
                return
            }
            let factor = self.ayuDesignFactor(scroll: self.pageScroller.offset, expand: self.pageMotion.state.expand)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.headerView.ayuDesignPoses = self.ayuHeaderDesignPoses(factor: factor)
            self.headerView.ayuApplyDesignPosesOnly()
            self.ayuApplyPageDesign(factor: factor)
            CATransaction.commit()
        }
    }

    private func ayuDesignRect(_ rect: CGRect, pose: ProfileHeaderView.AyuDesignPose) -> CGRect {
        let size = CGSize(width: rect.width * pose.scale, height: rect.height * pose.scale)
        return CGRect(x: rect.midX + pose.offset.x - size.width / 2.0, y: rect.midY + pose.offset.y - size.height / 2.0, width: size.width, height: size.height)
    }

    private func ayuCardAffine(_ pose: ProfileHeaderView.AyuDesignPose) -> CGAffineTransform? {
        if pose.offset == CGPoint() && abs(pose.scale - 1.0) < 0.0001 {
            return nil
        }
        return CGAffineTransform(translationX: pose.offset.x, y: pose.offset.y).scaledBy(x: pose.scale, y: pose.scale)
    }

    private func ayuApplyCards(factor: CGFloat) -> [String: CGRect] {
        let designer = self.ayuDesigner
        let cards = self.ayuDesigner.info == nil ? [:] : (self.host?.pageCoreAyuDesignCards ?? [:])
        var active = Set<ObjectIdentifier>()
        var rects: [String: CGRect] = [:]
        for (key, view) in cards {
            var pose = self.ayuDesignPose(key, factor: factor)
            let height = view.bounds.height
            if height > 1.0 {
                pose.offset.y -= height * (1.0 - pose.scale) / 2.0
            }
            let id = ObjectIdentifier(view)
            self.ayuDesignApply(view, pose: pose)
            designer.transformedCards[id] = AyuWeakView(view)
            active.insert(id)
            if let affine = self.ayuCardAffine(pose) {
                self.pageContentView.ayuHitTransforms[id] = affine
            } else {
                self.pageContentView.ayuHitTransforms.removeValue(forKey: id)
            }
            if view.bounds.width > 1.0 && view.bounds.height > 1.0 {
                rects[key] = self.ayuDesignRect(view.bounds, pose: pose)
            }
        }
        for (id, weak) in designer.transformedCards where !active.contains(id) {
            designer.transformedCards.removeValue(forKey: id)
            self.pageContentView.ayuHitTransforms.removeValue(forKey: id)
            if let view = weak.view {
                if !CATransform3DIsIdentity(view.layer.sublayerTransform) {
                    view.layer.sublayerTransform = CATransform3DIdentity
                }
                self.ayuDesignSetAlpha(view.layer, 1.0)
            }
        }
        return rects
    }

    private func ayuApplyStickers() {
        let designer = self.ayuDesigner
        let info = designer.info
        let sources: [String: AyuProfileStickerSource] = (self.isEditing || self.isSearching) ? [:] : (info?.stickers ?? [:])
        for (slot, view) in designer.stickerViews where sources[slot] == nil {
            view.setMedia(url: nil, isVideo: false)
            view.removeFromSuperview()
            designer.stickerViews.removeValue(forKey: slot)
        }
        let width = self.pageScroller.bounds.width
        guard let info, !sources.isEmpty, width > 1.0 else {
            return
        }
        let anchor = self.host?.pageCoreAyuStickerAnchorView
        for slot in AyuGramProfileLayoutItem.stickerSlots {
            guard let source = sources[slot] else {
                continue
            }
            let view: AyuGramProfileMediaView
            if let current = designer.stickerViews[slot] {
                view = current
            } else {
                view = AyuGramProfileMediaView(frame: CGRect())
                view.showsShade = false
                view.layer.cornerCurve = .continuous
                if let anchor, anchor.superview === self.pageContentView {
                    self.pageContentView.insertSubview(view, belowSubview: anchor)
                } else {
                    self.pageContentView.addSubview(view)
                }
                designer.stickerViews[slot] = view
            }
            view.setMedia(url: source.url, isVideo: source.isVideo)
            view.backgroundColor = source.url == nil ? UIColor(white: 0.5, alpha: 0.25) : .clear
            view.isActive = true
            let geometry = info.stickerGeometry(slot, source: source, width: width)
            if view.bounds != geometry.bounds {
                view.bounds = geometry.bounds
            }
            let center = CGPoint(x: geometry.center.x, y: geometry.center.y + self.ayuStickerShift(geometry))
            if view.center != center {
                view.center = center
            }
            if view.layer.cornerRadius != geometry.cornerRadius {
                view.layer.cornerRadius = geometry.cornerRadius
            }
            view.alpha = geometry.alpha
            view.isHidden = geometry.isHidden
        }
    }

    func ayuApplyPageDesign(factor: CGFloat) {
        let hasInfo = self.ayuDesigner.info != nil
        let buttonsView = self.host?.pageCoreIslandAnchorView
        self.ayuApplyStickers()
        let cardFactor: CGFloat = self.isEditing ? 0.0 : 1.0
        let cardRects = self.ayuApplyCards(factor: cardFactor)
        if !hasInfo && self.ayuDesigner.opacity.isEmpty && self.ayuDesigner.frames.isEmpty {
            for view in [self.balancePillView as UIView?, self.musicIslandView as UIView?, buttonsView].compactMap({ $0 }) {
                if !CATransform3DIsIdentity(view.layer.sublayerTransform) {
                    view.layer.sublayerTransform = CATransform3DIdentity
                }
                if view.transform != .identity {
                    view.transform = .identity
                }
            }
            if let buttonsView {
                buttonsView.isUserInteractionEnabled = true
            }
            for view in [self.giftOrbits?.backContainer, self.giftOrbits?.frontContainer].compactMap({ $0 }) {
                if !CATransform3DIsIdentity(view.layer.sublayerTransform) {
                    view.layer.sublayerTransform = CATransform3DIdentity
                }
            }
            return
        }
        let balancePose = self.ayuDesignPose("balance", factor: cardFactor)
        let musicPose = self.ayuDesignPose("music", factor: cardFactor)
        let bubblesPose = self.ayuDesignPose("bubbles", factor: factor)
        let buttonsPose = self.ayuDesignPose("buttons", factor: cardFactor)
        if let view = self.balancePillView {
            self.ayuDesignApplyView(view, pose: balancePose)
        }
        if let view = self.musicIslandView {
            self.ayuDesignApplyView(view, pose: musicPose)
        }
        if let buttonsView {
            self.ayuDesignApplyView(buttonsView, pose: buttonsPose)
            buttonsView.isUserInteractionEnabled = self.ayuDesigner.info?.designing == true ? false : (buttonsPose.alpha > 0.01)
        }
        var orbitPivot: CGPoint?
        if let orbits = self.giftOrbits {
            let avatar = self.headerView.avatarContainer
            for container in [orbits.backContainer, orbits.frontContainer] {
                let bounds = container.bounds
                let pivotInContainer = avatar.superview?.convert(avatar.center, to: container) ?? CGPoint(x: bounds.midX, y: bounds.midY)
                let pivot = CGPoint(x: pivotInContainer.x - bounds.midX, y: pivotInContainer.y - bounds.midY)
                orbitPivot = pivotInContainer
                self.ayuDesignApply(container, pose: bubblesPose, pivot: pivot)
            }
        }
        guard let designing = self.ayuDesigner.info?.designing, designing, let gestureView = self.ayuDesignerGestureView() else {
            self.ayuRemoveDesignerGestures()
            return
        }
        self.ayuDesigner.lastLayoutWidth = self.pageScroller.bounds.width
        var frames: [String: CGRect] = [:]
        for key in ["avatar", "title", "status", "server"] {
            if let rect = self.headerView.ayuDesignFrame(key, in: gestureView), rect.width > 1.0, rect.height > 1.0 {
                frames[key] = rect
            }
        }
        if let view = self.balancePillView, view.superview != nil, !view.isHidden {
            frames["balance"] = view.convert(view.bounds, to: gestureView)
        }
        if let view = self.musicIslandView, view.superview != nil, !view.isHidden {
            frames["music"] = view.convert(view.bounds, to: gestureView)
        }
        if let buttonsView, buttonsView.superview != nil, !buttonsView.isHidden, buttonsView.bounds.width > 1.0, buttonsView.bounds.height > 1.0 {
            frames["buttons"] = buttonsView.convert(buttonsView.bounds, to: gestureView)
        }
        if let orbits = self.giftOrbits, let pivot = orbitPivot, orbits.frontContainer.superview != nil {
            let center = orbits.frontContainer.convert(pivot, to: gestureView)
            let radius: CGFloat = 130.0
            frames["bubbles"] = self.ayuDesignRect(CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0), pose: bubblesPose)
        }
        let cards = self.host?.pageCoreAyuDesignCards ?? [:]
        for (key, rect) in cardRects {
            if let view = cards[key] {
                frames[key] = view.convert(rect, to: gestureView)
            }
        }
        for (slot, view) in self.ayuDesigner.stickerViews where !view.isHidden || (self.ayuDesigner.info?.layout[slot]?.hidden ?? false) {
            frames[slot] = view.convert(view.bounds, to: gestureView)
        }
        self.ayuDesigner.frames = frames
        self.ayuInstallDesignerGestures(on: gestureView)
        self.ayuUpdateDesignerOutline()
    }

    private func ayuDesignerGestureView() -> UIView? {
        return self.pageScroller.superview
    }

    private func ayuInstallDesignerGestures(on view: UIView) {
        let designer = self.ayuDesigner
        if let shield = designer.shield, shield.superview === view {
            if shield.frame != view.bounds {
                shield.frame = view.bounds
            }
            if view.subviews.last !== shield {
                view.bringSubviewToFront(shield)
            }
            return
        }
        self.ayuRemoveDesignerGestures()
        let shield = AyuProfileDesignerShieldView(frame: view.bounds)
        shield.backgroundColor = .clear
        view.addSubview(shield)
        let tap = UITapGestureRecognizer(target: designer, action: #selector(AyuProfileDesignerContext.tapped(_:)))
        let pan = UIPanGestureRecognizer(target: designer, action: #selector(AyuProfileDesignerContext.panned(_:)))
        pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: designer, action: #selector(AyuProfileDesignerContext.pinched(_:)))
        for recognizer in [tap, pan, pinch] as [UIGestureRecognizer] {
            recognizer.delegate = designer
            shield.addGestureRecognizer(recognizer)
        }
        designer.recognizers = [tap, pan, pinch]
        designer.shield = shield
        if designer.savedScrollEnabled == nil {
            designer.savedScrollEnabled = self.pageScroller.isScrollEnabled
        }
        self.pageScroller.isScrollEnabled = false
        if abs(self.pageScroller.offset) > 0.5 {
            self.pageScroller.setOffset(0.0)
            self.pageMotion.inputsChanged()
        }
    }

    func ayuRemoveDesignerGestures() {
        let designer = self.ayuDesigner
        if let shield = designer.shield {
            for recognizer in designer.recognizers {
                shield.removeGestureRecognizer(recognizer)
            }
            shield.removeFromSuperview()
        }
        designer.recognizers = []
        designer.shield = nil
        if let saved = designer.savedScrollEnabled {
            designer.savedScrollEnabled = nil
            self.pageScroller.isScrollEnabled = saved
        }
        designer.outline?.removeFromSuperlayer()
        designer.outline = nil
        designer.handle?.removeFromSuperlayer()
        designer.handle = nil
        designer.frames = [:]
    }

    private func ayuUpdateDesignerOutline() {
        let designer = self.ayuDesigner
        guard let shield = designer.shield, let selected = AyuGramProfileDesigner.shared.selected, let frame = designer.frames[selected] else {
            designer.outline?.removeFromSuperlayer()
            designer.outline = nil
            designer.handle?.removeFromSuperlayer()
            designer.handle = nil
            return
        }
        let accent = (self.presentationData?.theme.list.itemAccentColor ?? .white).cgColor
        let outline: CAShapeLayer
        if let current = designer.outline {
            outline = current
        } else {
            outline = CAShapeLayer()
            outline.fillColor = UIColor.clear.cgColor
            outline.lineWidth = 2.0
            outline.lineDashPattern = [6, 4]
            designer.outline = outline
        }
        let handle: CAShapeLayer
        if let current = designer.handle {
            handle = current
        } else {
            handle = CAShapeLayer()
            handle.strokeColor = UIColor.white.cgColor
            handle.lineWidth = 2.0
            handle.shadowColor = UIColor.black.cgColor
            handle.shadowOpacity = 0.35
            handle.shadowRadius = 3.0
            handle.shadowOffset = CGSize()
            designer.handle = handle
        }
        if outline.superlayer !== shield.layer {
            outline.removeFromSuperlayer()
            shield.layer.addSublayer(outline)
        }
        if handle.superlayer !== shield.layer || shield.layer.sublayers?.last !== handle {
            handle.removeFromSuperlayer()
            shield.layer.addSublayer(handle)
        }
        outline.strokeColor = accent
        handle.fillColor = accent
        outline.frame = shield.bounds
        handle.frame = shield.bounds
        let rect = frame.insetBy(dx: -6.0, dy: -6.0)
        outline.path = UIBezierPath(roundedRect: rect, cornerRadius: 10.0).cgPath
        let radius = AyuProfileDesignerContext.handleRadius
        handle.path = UIBezierPath(ovalIn: CGRect(x: rect.maxX - radius, y: rect.maxY - radius, width: radius * 2.0, height: radius * 2.0)).cgPath
    }

    func ayuUpdateServerPresence() {
        let designer = self.ayuDesigner
        guard let context = self.context, self.controller?.ayuShowsServerPresence == true else {
            designer.serverPresenceTimer?.invalidate()
            designer.serverPresenceTimer = nil
            designer.serverText = nil
            return
        }
        if designer.effectsPaused {
            designer.serverText = self.ayuServerPresenceText()
            return
        }
        if designer.serverPresenceTimer == nil {
            let timer = SwiftSignalKit.Timer(timeout: 5.0, repeat: true, completion: { [weak self] in
                guard let self, self.pageScroller.window != nil, !AyuGramRenderGate.isSuspended, UIApplication.shared.applicationState == .active, AyuGramThermalBudget.tier != .critical else {
                    return
                }
                self.ayuRequestServerPresence(context: context)
            }, queue: .mainQueue())
            designer.serverPresenceTimer = timer
            timer.start()
            self.ayuRequestServerPresence(context: context)
        }
        designer.serverText = self.ayuServerPresenceText()
    }

    private func ayuServerPresenceText() -> String? {
        let designer = self.ayuDesigner
        guard let presentationData = self.presentationData, let presence = designer.serverPresence, let receivedAt = designer.serverPresenceReceivedAt, Date().timeIntervalSince(receivedAt) < 30.0 else {
            return nil
        }
        let (status, _) = stringAndActivityForUserPresence(strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, presence: presence, relativeTo: Int32(Date().timeIntervalSince1970), expanded: true)
        return i18n("Ayu.ServerPresence", presentationData.strings.baseLanguageCode, status)
    }

    private func ayuRequestServerPresence(context: AccountContext) {
        let designer = self.ayuDesigner
        if designer.serverPresenceInFlight {
            if designer.serverText != self.ayuServerPresenceText() {
                self.host?.pageCoreNeedsUpdate(transition: .immediate)
            }
            return
        }
        designer.serverPresenceInFlight = true
        designer.serverPresenceDisposable.set((context.engine.peers.ayuAccountServerPresence()
        |> deliverOnMainQueue).startStrict(next: { [weak self] presence in
            guard let self else {
                return
            }
            if let presence {
                self.ayuDesigner.serverPresence = presence
                self.ayuDesigner.serverPresenceReceivedAt = Date()
            }
            if self.ayuDesigner.serverText != self.ayuServerPresenceText() {
                self.host?.pageCoreNeedsUpdate(transition: .immediate)
            }
        }, completed: { [weak self] in
            self?.ayuDesigner.serverPresenceInFlight = false
        }))
    }
}
