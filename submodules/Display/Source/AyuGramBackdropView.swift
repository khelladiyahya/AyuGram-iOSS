import Foundation
import UIKit
import AVFoundation
import ImageIO
import SGSimpleSettings

enum AyuGramBackdropGate {
    static var allowsBlur: () -> Bool = {
        return !ProcessInfo.processInfo.isLowPowerModeEnabled && ProcessInfo.processInfo.thermalState == .nominal
    }
    static var allowsChatVideo: () -> Bool = {
        return !ProcessInfo.processInfo.isLowPowerModeEnabled && ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }
    static var allowsDecorativeMotion: () -> Bool = {
        return !ProcessInfo.processInfo.isLowPowerModeEnabled && ProcessInfo.processInfo.thermalState == .nominal
    }
}

public final class AyuGramBackdropView: UIView {
    public typealias Scope = AyuGramAppearanceScope
    private let scope: Scope
    private let imageView = UIImageView()
    private let gradientLayer = CAGradientLayer()
    private var appliedGradient: AyuGramChatListGradient?
    private var gradientAnimating = false
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
    private let dimView = UIView()
    private let rowTintView = UIView()
    private var renderer: AyuGramSilentVideoRenderer?
    private var videoTransform = CGAffineTransform.identity
    private var videoReady = false
    private var imageGenerator: AVAssetImageGenerator?
    private var url: URL?
    private var generation = 0
    private var observers: [NSObjectProtocol] = []
    public var visibilityChanged: ((Bool) -> Void)?
    /// Chat list rows are drawn transparent over the custom media; this tint
    /// (row colour at the chosen row opacity) covers the whole screen so the
    /// header area and the rows share one shade.
    public var rowTint: UIColor? {
        didSet { applyRowTint(AyuGramAppearance.shared.effectiveSettings(for: scope)) }
    }
    public var overlayColor: UIColor = .systemBackground {
        didSet { dimView.backgroundColor = overlayColor.withAlphaComponent(dimAmount(AyuGramAppearance.shared.effectiveSettings(for: scope))) }
    }
    public init(scope: Scope) {
        self.scope = scope
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFill
        addSubview(imageView)
        gradientLayer.isHidden = true
        layer.addSublayer(gradientLayer)
        addSubview(blurView)
        addSubview(dimView)
        addSubview(rowTintView)
        for name in [AyuGramAppearance.didChange, UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification, Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.reload() })
        }
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        imageGenerator?.cancelAllCGImageGeneration()
        renderer?.stop()
    }
    public func reload() {
        applyParallax()
        let settings = AyuGramAppearance.shared.effectiveSettings(for: scope)
        let enabled = scope == .chatList ? settings.chatList : settings.conversations
        let gradient = enabled && scope == .chatList ? settings.activeGradient : nil
        let nextURL = enabled && gradient == nil ? AyuGramAppearance.shared.mediaURL(for: scope) : nil
        isHidden = nextURL == nil && gradient == nil
        applyGradient(gradient)
        if url != nextURL {
            generation += 1
            url = nextURL
            imageGenerator?.cancelAllCGImageGeneration()
            imageGenerator = nil
            renderer?.stop()
            renderer?.layer.removeFromSuperlayer()
            renderer = nil
            videoReady = false
            videoTransform = .identity
            imageView.image = nil
            if let nextURL {
                loadImage(nextURL, video: settings.isVideo)
                if settings.isVideo {
                    let generation = self.generation
                    let asset = AVURLAsset(url: nextURL)
                    asset.loadValuesAsynchronously(forKeys: ["tracks"]) { [weak self] in
                        guard let track = asset.tracks(withMediaType: .video).first else { return }
                        let transform = track.preferredTransform
                        DispatchQueue.main.async { [weak self] in
                            guard let self, self.url == nextURL, self.generation == generation else { return }
                            let renderer = AyuGramSilentVideoRenderer(url: nextURL, powerRule: .chatVideo)
                            renderer.layer.isHidden = true
                            renderer.firstFrameDisplayed = { [weak self, weak renderer] in
                                guard let self, let renderer, self.renderer === renderer else { return }
                                self.videoReady = true
                                self.updatePlayback()
                            }
                            self.videoTransform = transform
                            self.layer.insertSublayer(renderer.layer, at: 0)
                            self.renderer = renderer
                            self.setNeedsLayout()
                            self.updatePlayback()
                        }
                    }
                }
            }
        }
        let blurAllowed = gradient == nil && settings.blur > 0.01 && AyuGramBackdropGate.allowsBlur()
        blurView.isHidden = !blurAllowed
        blurView.effect = blurAllowed ? UIBlurEffect(style: .regular) : nil
        blurView.alpha = blurAllowed ? CGFloat(settings.blur) : 0.0
        dimView.backgroundColor = overlayColor.withAlphaComponent(dimAmount(settings))
        applyRowTint(settings)
        updatePlayback()
        visibilityChanged?(nextURL != nil || gradient != nil)
    }
    private func dimAmount(_ settings: AyuGramAppearanceSettings) -> CGFloat {
        if scope == .chatList && settings.chatList && settings.activeGradient != nil {
            return CGFloat(settings.resolvedGradientDim)
        }
        return CGFloat(settings.dim)
    }
    private func applyGradient(_ gradient: AyuGramChatListGradient?) {
        if appliedGradient == gradient {
            return
        }
        appliedGradient = gradient
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.removeAnimation(forKey: "ayuGradient")
        gradientAnimating = false
        if let gradient {
            gradientLayer.colors = gradient.colors.map(ayuGradientColor)
            let radians = gradient.angle * .pi / 180.0
            let dx = CGFloat(sin(radians)) * 0.5
            let dy = CGFloat(-cos(radians)) * 0.5
            gradientLayer.startPoint = CGPoint(x: 0.5 - dx, y: 0.5 - dy)
            gradientLayer.endPoint = CGPoint(x: 0.5 + dx, y: 0.5 + dy)
            gradientLayer.isHidden = false
        } else {
            gradientLayer.colors = nil
            gradientLayer.isHidden = true
        }
        CATransaction.commit()
    }
    private func updateGradientAnimation() {
        guard let gradient = appliedGradient else {
            return
        }
        let shouldAnimate = gradient.animated && window != nil && !isHidden && UIApplication.shared.applicationState == .active && !UIAccessibility.isReduceMotionEnabled && AyuGramBackdropGate.allowsDecorativeMotion()
        if shouldAnimate == gradientAnimating {
            return
        }
        gradientAnimating = shouldAnimate
        if shouldAnimate {
            let colors = gradient.colors.map(ayuGradientColor)
            var shifted = colors
            shifted.append(shifted.removeFirst())
            let animation = CABasicAnimation(keyPath: "colors")
            animation.fromValue = colors
            animation.toValue = shifted
            animation.duration = 6.0 / gradient.resolvedSpeed
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            gradientLayer.add(animation, forKey: "ayuGradient")
        } else {
            gradientLayer.removeAnimation(forKey: "ayuGradient")
        }
    }
    private func applyRowTint(_ settings: AyuGramAppearanceSettings) {
        rowTintView.backgroundColor = rowTint?.withAlphaComponent(CGFloat(settings.rowOpacity))
        rowTintView.isHidden = rowTint == nil
    }
    private func loadImage(_ url: URL, video: Bool) {
        let generation = self.generation
        if video {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1536, height: 1536)
            imageGenerator = generator
            generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: .zero)]) { [weak self] _, image, _, result, _ in
                let thumbnail = result == .succeeded ? image.map { UIImage(cgImage: $0) } : nil
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.url == url, self.generation == generation else { return }
                    self.imageView.image = thumbnail
                    self.imageGenerator = nil
                    self.updatePlayback()
                }
            }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let image: UIImage?
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let options: [String: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways as String: true,
                    kCGImageSourceCreateThumbnailWithTransform as String: true,
                    kCGImageSourceThumbnailMaxPixelSize as String: 1536,
                    kCGImageSourceShouldCacheImmediately as String: true
                ]
                image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
            } else { image = nil }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.url == url, self.generation == generation else { return }
                self.imageView.image = image
                self.updatePlayback()
            }
        }
    }
    private func updatePlayback() {
        let settings = AyuGramAppearance.shared.effectiveSettings(for: scope)
        let thermalOk = AyuGramBackdropGate.allowsChatVideo()
        let playing = window != nil && !isHidden && alpha > 0.01 && UIApplication.shared.applicationState == .active && settings.animateVideo && thermalOk && !UIAccessibility.isReduceMotionEnabled
        if playing { renderer?.start() } else { renderer?.stop() }
        if let videoLayer = renderer?.layer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            videoLayer.isHidden = !settings.isVideo || !playing || !videoReady
            CATransaction.commit()
        }
        imageView.isHidden = appliedGradient != nil || (settings.isVideo && playing && videoReady)
        updateGradientAnimation()
    }
    public override func didMoveToWindow() { super.didMoveToWindow(); updatePlayback() }
    private var parallaxApplied = false
    private func applyParallax() {
        let enabled = AyuGramAppearance.shared.settings.parallax == true && !UIAccessibility.isReduceMotionEnabled && AyuGramBackdropGate.allowsDecorativeMotion()
        if enabled == parallaxApplied {
            return
        }
        parallaxApplied = enabled
        for effect in imageView.motionEffects {
            imageView.removeMotionEffect(effect)
        }
        if enabled {
            let horizontal = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
            horizontal.minimumRelativeValue = -20.0
            horizontal.maximumRelativeValue = 20.0
            let vertical = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
            vertical.minimumRelativeValue = -20.0
            vertical.maximumRelativeValue = 20.0
            let group = UIMotionEffectGroup()
            group.motionEffects = [horizontal, vertical]
            imageView.addMotionEffect(group)
        }
        setNeedsLayout()
    }
    public override func layoutSubviews() {
        super.layoutSubviews()
        applyParallax()
        imageView.frame = parallaxApplied ? bounds.insetBy(dx: -24.0, dy: -24.0) : bounds
        blurView.frame = bounds
        dimView.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
        rowTintView.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let videoLayer = renderer?.layer {
            // Sample buffer layers ignore the track orientation; apply its quarter turns.
            let angle = atan2(videoTransform.b, videoTransform.a)
            let quarterTurns = Int((angle / (.pi / 2.0)).rounded()) & 3
            let size = quarterTurns % 2 == 1 ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
            videoLayer.setAffineTransform(.identity)
            videoLayer.bounds = CGRect(origin: .zero, size: size)
            videoLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
            videoLayer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(quarterTurns) * .pi / 2.0))
        }
        CATransaction.commit()
    }
}

private func ayuGradientColor(_ value: UInt32) -> CGColor {
    let red = CGFloat((value >> 16) & 0xff) / 255.0
    let green = CGFloat((value >> 8) & 0xff) / 255.0
    let blue = CGFloat(value & 0xff) / 255.0
    return UIColor(red: red, green: green, blue: blue, alpha: 1.0).cgColor
}
