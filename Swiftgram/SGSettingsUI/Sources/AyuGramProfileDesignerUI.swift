import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import UndoUI
import SGSimpleSettings
import SGStrings
import AyuGramProfileExtras

private func ayuDesignerElementTitle(_ element: String, locale: String) -> String {
    if AyuGramProfileDesigner.isSticker(element) {
        return i18n("Ayu.Designer.Element.media", locale)
    }
    return i18n("Ayu.Designer.Element." + element, locale)
}

private final class AyuProfileDesignerPanel: UIView {
    private let locale: String
    private let accent: UIColor
    private let blur: UIVisualEffectView
    private let titleLabel = UILabel()
    private let mediaButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let hideButton = UIButton(type: .system)
    private let resetButton = UIButton(type: .system)
    private let opacityIcon = UIImageView()
    private let opacitySlider = UISlider()
    private let cornerLabel = UILabel()
    private let cornerSlider = UISlider()
    private let cornerValue = UILabel()
    private let avatarBlurLabel = UILabel()
    private let avatarBlurSwitch = UISwitch()
    private let viewerControl: UISegmentedControl
    private let resetAllButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let allowsMedia: Bool
    private var observer: NSObjectProtocol?
    private var finished = false
    private let sessionId = AyuGramProfileDesigner.shared.sessionId
    private var lastRefreshState: (selected: String?, hidden: Bool, alpha: Float, radius: Double, hasDraft: Bool, avatarBlur: Bool, status: String?, viewerIsContact: Bool)?

    var statusText: String? {
        didSet {
            if self.statusText != oldValue {
                self.refresh()
            }
        }
    }

    var cancel: (() -> Void)?
    var save: (() -> Void)?
    var addMedia: (() -> Void)?
    var deleteMedia: ((String) -> Void)?

    init(locale: String, theme: PresentationTheme, allowsMedia: Bool) {
        self.locale = locale
        self.accent = theme.list.itemAccentColor
        self.allowsMedia = allowsMedia
        self.blur = UIVisualEffectView(effect: UIBlurEffect(style: theme.overallDarkAppearance ? .systemThickMaterialDark : .systemThickMaterialLight))
        self.viewerControl = UISegmentedControl(items: [i18n("Ayu.Designer.Viewer.Stranger", locale), i18n("Ayu.Designer.Viewer.Contact", locale)])
        super.init(frame: CGRect())

        self.blur.layer.cornerRadius = 24.0
        self.blur.layer.cornerCurve = .continuous
        self.blur.clipsToBounds = true
        self.addSubview(self.blur)
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.3
        self.layer.shadowRadius = 18.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 6.0)

        let primary = theme.list.itemPrimaryTextColor
        self.titleLabel.font = ayuUIFont(15.0, .semibold)
        self.titleLabel.textColor = primary
        self.titleLabel.adjustsFontSizeToFitWidth = true
        self.titleLabel.minimumScaleFactor = 0.7

        for (button, symbol) in [(self.mediaButton, "photo.badge.plus"), (self.deleteButton, "trash"), (self.hideButton, "eye.slash"), (self.resetButton, "arrow.counterclockwise")] {
            button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold)), for: .normal)
            button.tintColor = self.accent
        }
        self.deleteButton.tintColor = theme.list.itemDestructiveColor
        self.mediaButton.isHidden = !allowsMedia
        self.mediaButton.addTarget(self, action: #selector(self.mediaPressed), for: .touchUpInside)
        self.deleteButton.addTarget(self, action: #selector(self.deletePressed), for: .touchUpInside)
        self.hideButton.addTarget(self, action: #selector(self.hidePressed), for: .touchUpInside)
        self.resetButton.addTarget(self, action: #selector(self.resetPressed), for: .touchUpInside)

        self.opacityIcon.image = UIImage(systemName: "circle.lefthalf.filled", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15.0, weight: .medium))
        self.opacityIcon.tintColor = theme.list.itemSecondaryTextColor
        self.opacityIcon.contentMode = .center
        self.opacitySlider.minimumValue = 0.05
        self.opacitySlider.maximumValue = 1.0
        self.opacitySlider.minimumTrackTintColor = self.accent
        self.opacitySlider.accessibilityLabel = i18n("Ayu.BadgeStudio.Opacity", locale)
        self.opacitySlider.addTarget(self, action: #selector(self.opacityChanged), for: .valueChanged)

        self.cornerLabel.font = ayuUIFont(14.0, .medium)
        self.cornerLabel.textColor = primary
        self.cornerLabel.text = i18n("Ayu.BadgeStudio.PictureCorners", locale)
        self.cornerLabel.adjustsFontSizeToFitWidth = true
        self.cornerLabel.minimumScaleFactor = 0.7
        self.cornerLabel.isAccessibilityElement = false
        self.cornerValue.font = UIFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .medium)
        self.cornerValue.textColor = theme.list.itemSecondaryTextColor
        self.cornerValue.textAlignment = .right
        self.cornerValue.isAccessibilityElement = false
        self.cornerSlider.maximumValue = Float(AyuGramProfileLayoutItem.maxCornerRadius)
        self.cornerSlider.minimumTrackTintColor = self.accent
        self.cornerSlider.accessibilityLabel = self.cornerLabel.text
        self.cornerSlider.addTarget(self, action: #selector(self.cornerChanged), for: .valueChanged)

        self.avatarBlurLabel.font = ayuUIFont(15.0, .medium)
        self.avatarBlurLabel.textColor = primary
        self.avatarBlurLabel.text = i18n("Ayu.ProfileExtras.BlurFromAvatar", locale)
        self.avatarBlurLabel.adjustsFontSizeToFitWidth = true
        self.avatarBlurLabel.minimumScaleFactor = 0.8
        self.avatarBlurLabel.isAccessibilityElement = false
        self.avatarBlurSwitch.accessibilityLabel = self.avatarBlurLabel.text
        self.avatarBlurSwitch.accessibilityHint = i18n("Ayu.ProfileExtras.BlurFromAvatarInfo", locale)
        self.avatarBlurSwitch.onTintColor = self.accent
        self.avatarBlurSwitch.addTarget(self, action: #selector(self.avatarBlurChanged), for: .valueChanged)

        self.viewerControl.accessibilityLabel = i18n("Ayu.Designer.Viewer", locale)
        self.viewerControl.selectedSegmentTintColor = self.accent
        self.viewerControl.setTitleTextAttributes([.font: ayuUIFont(13.0, .medium), .foregroundColor: primary], for: .normal)
        self.viewerControl.setTitleTextAttributes([.font: ayuUIFont(13.0, .semibold), .foregroundColor: UIColor.white], for: .selected)
        self.viewerControl.selectedSegmentIndex = AyuGramProfileDesigner.shared.viewerIsContact ? 1 : 0
        self.viewerControl.addTarget(self, action: #selector(self.viewerChanged), for: .valueChanged)

        self.resetAllButton.setTitle(i18n("Ayu.Designer.ResetAll", locale), for: .normal)
        self.resetAllButton.tintColor = theme.list.itemDestructiveColor
        self.resetAllButton.titleLabel?.font = ayuUIFont(15.0, .medium)
        self.resetAllButton.addTarget(self, action: #selector(self.resetAllPressed), for: .touchUpInside)

        self.cancelButton.setTitle(i18n("Ayu.Designer.Cancel", locale), for: .normal)
        self.cancelButton.tintColor = primary
        self.cancelButton.titleLabel?.font = ayuUIFont(16.0, .medium)
        self.cancelButton.addTarget(self, action: #selector(self.cancelPressed), for: .touchUpInside)

        self.saveButton.setTitle(i18n("Ayu.Designer.Save", locale), for: .normal)
        self.saveButton.setTitleColor(.white, for: .normal)
        self.saveButton.backgroundColor = self.accent
        self.saveButton.titleLabel?.font = ayuUIFont(16.0, .semibold)
        self.saveButton.layer.cornerRadius = 14.0
        self.saveButton.layer.cornerCurve = .continuous
        self.saveButton.addTarget(self, action: #selector(self.savePressed), for: .touchUpInside)
        self.spinner.color = .white
        self.spinner.hidesWhenStopped = true
        self.saveButton.addSubview(self.spinner)

        for button in [self.resetAllButton, self.cancelButton, self.saveButton] {
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.65
        }
        for view in [self.titleLabel, self.mediaButton, self.deleteButton, self.hideButton, self.resetButton, self.opacityIcon, self.opacitySlider, self.cornerLabel, self.cornerSlider, self.cornerValue, self.avatarBlurLabel, self.avatarBlurSwitch, self.viewerControl, self.resetAllButton, self.cancelButton, self.saveButton] as [UIView] {
            self.blur.contentView.addSubview(view)
        }

        self.observer = NotificationCenter.default.addObserver(forName: AyuGramProfileDesigner.didChange, object: nil, queue: .main, using: { [weak self] _ in
            self?.refresh()
        })
        self.refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
        if !self.finished && self.sessionId == AyuGramProfileDesigner.shared.sessionId {
            AyuGramProfileDesigner.shared.end()
        }
    }

    var isFinished: Bool {
        return self.finished
    }

    func markFinished() {
        self.finished = true
    }

    func setBusy(_ busy: Bool) {
        self.isUserInteractionEnabled = !busy
        self.saveButton.isEnabled = !busy
        self.cancelButton.isEnabled = !busy
        self.avatarBlurSwitch.isEnabled = !busy
        self.viewerControl.isEnabled = !busy
        self.saveButton.setTitle(busy ? "" : i18n("Ayu.Designer.Save", self.locale), for: .normal)
        if busy {
            self.spinner.startAnimating()
        } else {
            self.spinner.stopAnimating()
        }
    }

    private func refresh() {
        let designer = AyuGramProfileDesigner.shared
        let selected = designer.selected
        let item = selected.map { designer.item($0) }
        let hidden = item?.hidden ?? false
        let alpha = Float(item?.alpha ?? 1.0)
        let radius = item?.cornerRadius ?? AyuGramProfileLayoutItem.defaultCornerRadius
        let hasDraft = designer.hasChanges || !designer.draft.filter({ !AyuGramProfileDesigner.isSticker($0.key) }).isEmpty
        let status = self.statusText
        if let last = self.lastRefreshState, last.selected == selected && last.hidden == hidden && abs(last.alpha - alpha) < 0.001 && last.radius == radius && last.hasDraft == hasDraft && last.avatarBlur == designer.blurFromAvatar && last.status == status && last.viewerIsContact == designer.viewerIsContact {
            return
        }
        self.lastRefreshState = (selected, hidden, alpha, radius, hasDraft, designer.blurFromAvatar, status, designer.viewerIsContact)
        let showAvatarBlur = self.allowsMedia && selected == nil
        self.avatarBlurLabel.isHidden = !showAvatarBlur
        self.avatarBlurSwitch.isHidden = !showAvatarBlur
        self.avatarBlurSwitch.isOn = designer.blurFromAvatar
        self.opacityIcon.isHidden = showAvatarBlur
        self.opacitySlider.isHidden = showAvatarBlur
        if let selected {
            self.titleLabel.text = status ?? ayuDesignerElementTitle(selected, locale: self.locale)
            self.hideButton.isEnabled = true
            self.resetButton.isEnabled = true
            self.opacitySlider.isEnabled = !hidden
            if !self.opacitySlider.isTracking {
                self.opacitySlider.value = alpha
            }
            self.hideButton.setImage(UIImage(systemName: hidden ? "eye" : "eye.slash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold)), for: .normal)
        } else {
            self.titleLabel.text = status ?? i18n("Ayu.Designer.Hint", self.locale)
            self.hideButton.isEnabled = false
            self.resetButton.isEnabled = false
            self.opacitySlider.isEnabled = false
            self.opacitySlider.value = 1.0
        }
        let viewerIndex = designer.viewerIsContact ? 1 : 0
        if self.viewerControl.selectedSegmentIndex != viewerIndex {
            self.viewerControl.selectedSegmentIndex = viewerIndex
        }
        let hideViewer = selected != nil
        if self.viewerControl.isHidden != hideViewer {
            self.viewerControl.isHidden = hideViewer
            self.invalidateIntrinsicContentSize()
        }
        let isSticker = selected.map(AyuGramProfileDesigner.isSticker) ?? false
        self.deleteButton.isHidden = !isSticker
        let hideCorners = !isSticker
        if self.cornerSlider.isHidden != hideCorners {
            self.cornerLabel.isHidden = hideCorners
            self.cornerSlider.isHidden = hideCorners
            self.cornerValue.isHidden = hideCorners
            self.invalidateIntrinsicContentSize()
        }
        if isSticker {
            self.cornerSlider.isEnabled = !hidden
            if !self.cornerSlider.isTracking {
                self.cornerSlider.value = Float(radius)
            }
            self.cornerValue.text = "\(Int(radius.rounded())) pt"
            self.cornerSlider.accessibilityValue = self.cornerValue.text
        }
        self.mediaButton.isEnabled = status == nil
        self.resetAllButton.isEnabled = designer.blurFromAvatar || !designer.draft.filter({ !AyuGramProfileDesigner.isSticker($0.key) }).isEmpty
        self.setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize {
        return CGSize(width: 520.0, height: self.cornerSlider.isHidden && self.viewerControl.isHidden ? 148.0 : 190.0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = self.bounds
        self.blur.frame = bounds
        self.layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 24.0).cgPath
        let inset: CGFloat = 16.0
        let width = bounds.width - inset * 2.0
        var right = bounds.width - inset
        for button in [self.resetButton, self.hideButton, self.deleteButton, self.mediaButton] where !button.isHidden {
            button.frame = CGRect(x: right - 36.0, y: 7.0, width: 36.0, height: 36.0)
            right -= 44.0
        }
        self.titleLabel.frame = CGRect(x: inset, y: 14.0, width: max(40.0, right - inset), height: 22.0)
        self.opacityIcon.frame = CGRect(x: inset, y: 48.0, width: 22.0, height: 30.0)
        self.opacitySlider.frame = CGRect(x: inset + 30.0, y: 48.0, width: width - 30.0, height: 30.0)
        self.avatarBlurSwitch.sizeToFit()
        self.avatarBlurSwitch.center = CGPoint(x: bounds.width - inset - self.avatarBlurSwitch.bounds.width / 2.0, y: 63.0)
        self.avatarBlurLabel.frame = CGRect(x: inset, y: 48.0, width: max(0.0, self.avatarBlurSwitch.frame.minX - inset - 12.0), height: 30.0)
        let labelWidth = min(floor(width * 0.38), ceil(self.cornerLabel.intrinsicContentSize.width))
        self.cornerLabel.frame = CGRect(x: inset, y: 90.0, width: labelWidth, height: 30.0)
        self.cornerValue.frame = CGRect(x: bounds.width - inset - 44.0, y: 90.0, width: 44.0, height: 30.0)
        self.cornerSlider.frame = CGRect(x: self.cornerLabel.frame.maxX + 12.0, y: 90.0, width: max(0.0, width - labelWidth - 64.0), height: 30.0)
        self.viewerControl.frame = CGRect(x: inset, y: 89.0, width: width, height: 32.0)
        let actionsY = bounds.height - 56.0
        let resetWidth = min(110.0, floor(width / 3.0))
        let saveWidth = min(128.0, floor(width * 0.38))
        self.resetAllButton.frame = CGRect(x: inset, y: actionsY, width: resetWidth, height: 44.0)
        self.resetAllButton.contentHorizontalAlignment = .leading
        self.saveButton.frame = CGRect(x: bounds.width - inset - saveWidth, y: actionsY, width: saveWidth, height: 44.0)
        let cancelWidth = min(88.0, max(0.0, width - resetWidth - saveWidth - 16.0))
        self.cancelButton.frame = CGRect(x: self.saveButton.frame.minX - 8.0 - cancelWidth, y: actionsY, width: cancelWidth, height: 44.0)
        self.spinner.center = CGPoint(x: self.saveButton.bounds.midX, y: self.saveButton.bounds.midY)
    }

    @objc private func mediaPressed() {
        self.addMedia?()
    }

    @objc private func deletePressed() {
        guard let selected = AyuGramProfileDesigner.shared.selected, AyuGramProfileDesigner.isSticker(selected) else {
            return
        }
        self.deleteMedia?(selected)
    }

    @objc private func hidePressed() {
        let designer = AyuGramProfileDesigner.shared
        guard let selected = designer.selected else {
            return
        }
        designer.update(selected) { item in
            item.hidden = !item.hidden
        }
    }

    @objc private func resetPressed() {
        let designer = AyuGramProfileDesigner.shared
        guard let selected = designer.selected else {
            return
        }
        if AyuGramProfileDesigner.isSticker(selected) {
            designer.update(selected) { item in
                item.scale = 1.0
                item.alpha = 1.0
                item.hidden = false
                item.cornerRadius = nil
            }
        } else {
            designer.reset(selected)
        }
    }

    @objc private func viewerChanged() {
        AyuGramProfileDesigner.shared.setViewerIsContact(self.viewerControl.selectedSegmentIndex == 1)
    }

    @objc private func avatarBlurChanged() {
        AyuGramProfileDesigner.shared.setBlurFromAvatar(self.avatarBlurSwitch.isOn)
    }

    @objc private func opacityChanged() {
        let designer = AyuGramProfileDesigner.shared
        guard let selected = designer.selected else {
            return
        }
        let value = Double(self.opacitySlider.value)
        designer.update(selected) { item in
            item.alpha = value
        }
    }

    @objc private func cornerChanged() {
        let designer = AyuGramProfileDesigner.shared
        guard let selected = designer.selected, AyuGramProfileDesigner.isSticker(selected) else {
            return
        }
        let value = Double(self.cornerSlider.value.rounded())
        self.cornerSlider.value = Float(value)
        if (designer.item(selected).cornerRadius ?? AyuGramProfileLayoutItem.defaultCornerRadius) != value {
            designer.update(selected) { $0.cornerRadius = value }
        }
    }

    @objc private func resetAllPressed() {
        AyuGramProfileDesigner.shared.resetAll()
    }

    @objc private func cancelPressed() {
        self.cancel?()
    }

    @objc private func savePressed() {
        self.save?()
    }
}

private final class AyuProfileDesignerHostBox {
    weak var controller: ViewController?
}

private final class AyuProfileDesignerSession {
    let picker = AyuProfileMediaPicker()
    var exporter: AyuProfileVideoExporter?
    var preparing = false
}

func ayuGramOpenProfileDesigner(context: AccountContext, push: @escaping (ViewController) -> Void, present: @escaping (ViewController) -> Void) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let locale = presentationData.strings.baseLanguageCode
    let accountPeerId = context.account.peerId
    let accountId = accountPeerId.id._internalGetInt64Value()
    let rawId = ayuGramRawPeerId(accountPeerId)
    let hostBox = AyuProfileDesignerHostBox()
    let outerPresent = present
    let present: (ViewController) -> Void = { next in
        if let host = hostBox.controller, host.view.window != nil {
            host.present(next, in: .window(.root))
        } else {
            outerPresent(next)
        }
    }

    let showError: (String) -> Void = { key in
        present(textAlertController(context: context, title: nil, text: i18n(key, locale), actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]))
    }
    let showToast: (String) -> Void = { text in
        let data = context.sharedContext.currentPresentationData.with { $0 }
        present(UndoOverlayController(presentationData: data, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }))
    }

    AyuGramProfileRelay.shared.loadOwn(accountId: accountId, completion: { result in
        DispatchQueue.main.async {
            guard case let .success(own) = result else {
                showError("Ayu.Designer.LoadFailed")
                return
            }
            guard own.verified else {
                showError("Ayu.Designer.NeedVerify")
                return
            }
            let baseStyle = own.entry.style ?? AyuGramProfileStyle.standard
            let limits = own.limits
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: accountPeerId))
            |> deliverOnMainQueue).startStandalone(next: { peer in
                guard let peer else {
                    showError("Ayu.Designer.LoadFailed")
                    return
                }
                Task { @MainActor in
                    let designer = AyuGramProfileDesigner.shared
                    guard designer.activePeerId == nil else { return }
                    designer.begin(peerId: rawId, layout: baseStyle.layout ?? [:], blurFromAvatar: baseStyle.usesAvatarBlur, background: own.entry.background, stickerSlots: Set(own.entry.stickers.keys))
                    let sessionId = designer.sessionId
                    guard let controller = await context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .myProfile, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil) else {
                        if designer.sessionId == sessionId {
                            designer.end()
                        }
                        showError("Ayu.Designer.LoadFailed")
                        return
                    }
                    guard designer.sessionId == sessionId else { return }
                    let session = AyuProfileDesignerSession()
                    hostBox.controller = controller
                    session.picker.controller = controller
                    push(controller)
                    let panel = AyuProfileDesignerPanel(locale: locale, theme: presentationData.theme, allowsMedia: AyuGramVariant.isCustom)
                    panel.translatesAutoresizingMaskIntoConstraints = false
                    controller.view.addSubview(panel)
                    let safeArea = controller.view.safeAreaLayoutGuide
                    NSLayoutConstraint.activate([
                        panel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
                        panel.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -12.0),
                        panel.widthAnchor.constraint(lessThanOrEqualTo: safeArea.widthAnchor, constant: -24.0)
                    ])
                    controller.view.disablesInteractiveTransitionGestureRecognizerNow = { [weak panel] in
                        guard let panel else {
                            return false
                        }
                        return !panel.isFinished
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: { [weak panel, weak controller] in
                        guard let panel, let view = controller?.view else { return }
                        view.bringSubviewToFront(panel)
                    })

                    let finish: (@escaping () -> Void) -> Void = { [weak panel] proceed in
                        guard designer.sessionId == sessionId, !designer.saving else { return }
                        panel?.markFinished()
                        designer.end()
                        proceed()
                    }
                    let save: (@escaping () -> Void) -> Void = { [weak panel] proceed in
                        guard designer.sessionId == sessionId, !designer.saving else { return }
                        if session.preparing {
                            showToast(i18n("Ayu.Designer.WaitUpload", locale))
                            return
                        }
                        panel?.setBusy(true)
                        designer.save(accountId: accountId, baseStyle: baseStyle, progress: { value in
                            panel?.statusText = i18n("Ayu.ProfileExtras.Uploading", locale, "\(Int((value * 100.0).rounded()))%")
                        }, completion: { success in
                            panel?.statusText = nil
                            panel?.setBusy(false)
                            if success {
                                finish(proceed)
                                let data = context.sharedContext.currentPresentationData.with { $0 }
                                present(UndoOverlayController(presentationData: data, content: .succeed(text: i18n("Ayu.Designer.Saved", locale), timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }))
                            } else {
                                showError(designer.hasPublishedMedia ? "Ayu.Designer.PartialSave" : "Ayu.Designer.SaveFailed")
                            }
                        })
                    }
                    let requestExit: (@escaping () -> Void) -> Void = { proceed in
                        guard designer.sessionId == sessionId, !designer.saving else { return }
                        guard designer.hasChanges else {
                            finish(proceed)
                            return
                        }
                        let data = context.sharedContext.currentPresentationData.with { $0 }
                        present(textAlertController(context: context, title: i18n("Ayu.Designer.ExitTitle", locale), text: i18n(designer.hasPublishedMedia ? "Ayu.Designer.PartialSave" : "Ayu.Designer.ExitText", locale), actions: [
                            TextAlertAction(type: .defaultAction, title: i18n("Ayu.Designer.Save", locale), action: {
                                save(proceed)
                            }),
                            TextAlertAction(type: .destructiveAction, title: i18n("Ayu.Designer.Discard", locale), action: {
                                finish(proceed)
                            }),
                            TextAlertAction(type: .genericAction, title: data.strings.Common_Cancel, action: {})
                        ], actionLayout: .vertical))
                    }

                    let previousAttempt = controller.attemptNavigation
                    controller.attemptNavigation = { [weak panel] action in
                        guard let panel, !panel.isFinished else {
                            return previousAttempt(action)
                        }
                        requestExit(action)
                        return false
                    }

                    panel.cancel = { [weak controller] in
                        requestExit({
                            controller?.dismiss()
                        })
                    }
                    panel.save = { [weak controller] in
                        save({
                            controller?.dismiss()
                        })
                    }
                    panel.deleteMedia = { slot in
                        AyuGramProfileDesigner.shared.removeSticker(slot)
                    }
                    session.picker.completion = { [weak panel, weak session] url, isVideo in
                        guard let session, designer.sessionId == sessionId, !session.preparing, !designer.saving else {
                            if let url { try? FileManager.default.removeItem(at: url) }
                            return
                        }
                        guard let url else {
                            showError("Ayu.Designer.MediaFailed")
                            return
                        }
                        guard let slot = designer.freeStickerSlot() else {
                            try? FileManager.default.removeItem(at: url)
                            showToast(i18n("Ayu.Designer.MediaLimit", locale, "\(AyuGramProfileLayoutItem.stickerSlots.count)"))
                            return
                        }
                        session.preparing = true
                        panel?.statusText = i18n("Ayu.ProfileExtras.Preparing", locale)
                        let preparedMedia: (AyuPreparedProfileMedia?) -> Void = { [weak session] prepared in
                            session?.preparing = false
                            panel?.statusText = nil
                            guard designer.sessionId == sessionId else {
                                if let prepared { try? FileManager.default.removeItem(at: prepared.url) }
                                return
                            }
                            guard let prepared, designer.stageSticker(slot: slot, file: prepared.url, isVideo: prepared.isVideo, mime: prepared.mime, width: prepared.width, height: prepared.height) else {
                                if let prepared { try? FileManager.default.removeItem(at: prepared.url) }
                                showError("Ayu.Designer.MediaFailed")
                                return
                            }
                        }
                        if isVideo {
                            let exporter = AyuProfileVideoExporter(source: url, maxSeconds: limits.seconds, maxBytes: min(limits.video, 8388608), progress: { value in
                                panel?.statusText = i18n("Ayu.ProfileExtras.Preparing", locale) + " \(Int((value * 100.0).rounded()))%"
                            }, completion: { [weak session] prepared in
                                session?.exporter = nil
                                try? FileManager.default.removeItem(at: url)
                                preparedMedia(prepared)
                            })
                            session.exporter = exporter
                            exporter.start()
                        } else {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let prepared = ayuPrepareProfilePhoto(url, maxBytes: limits.photo)
                                try? FileManager.default.removeItem(at: url)
                                DispatchQueue.main.async {
                                    preparedMedia(prepared)
                                }
                            }
                        }
                    }
                    panel.addMedia = {
                        let data = context.sharedContext.currentPresentationData.with { $0 }
                        present(textAlertController(context: context, title: i18n("Ayu.Designer.AddMedia", locale), text: i18n("Ayu.Designer.AddMediaText", locale), actions: [
                            TextAlertAction(type: .defaultAction, title: i18n("Ayu.Designer.AddPhoto", locale), action: {
                                session.picker.choose(video: false)
                            }),
                            TextAlertAction(type: .defaultAction, title: i18n("Ayu.Designer.AddVideo", locale), action: {
                                session.picker.choose(video: true)
                            }),
                            TextAlertAction(type: .genericAction, title: data.strings.Common_Cancel, action: {})
                        ], actionLayout: .vertical))
                    }
                }
            })
        }
    })
}

