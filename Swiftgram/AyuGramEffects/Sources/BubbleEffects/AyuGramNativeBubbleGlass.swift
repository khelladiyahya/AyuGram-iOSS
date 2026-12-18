import Foundation
import UIKit
import SGSimpleSettings

public struct AyuGramBubbleGlassCorners: Equatable {
    public var topLeft: CGFloat
    public var topRight: CGFloat
    public var bottomLeft: CGFloat
    public var bottomRight: CGFloat

    public init(topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
    }

    func clamped(to size: CGSize) -> AyuGramBubbleGlassCorners {
        let limit = max(0.0, min(size.width, size.height) * 0.5)
        return AyuGramBubbleGlassCorners(topLeft: min(self.topLeft, limit), topRight: min(self.topRight, limit), bottomLeft: min(self.bottomLeft, limit), bottomRight: min(self.bottomRight, limit))
    }

    func path(size: CGSize) -> CGPath {
        let corners = self.clamped(to: size)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: corners.topLeft, y: 0.0))
        path.addLine(to: CGPoint(x: size.width - corners.topRight, y: 0.0))
        path.addArc(tangent1End: CGPoint(x: size.width, y: 0.0), tangent2End: CGPoint(x: size.width, y: corners.topRight), radius: corners.topRight)
        path.addLine(to: CGPoint(x: size.width, y: size.height - corners.bottomRight))
        path.addArc(tangent1End: CGPoint(x: size.width, y: size.height), tangent2End: CGPoint(x: size.width - corners.bottomRight, y: size.height), radius: corners.bottomRight)
        path.addLine(to: CGPoint(x: corners.bottomLeft, y: size.height))
        path.addArc(tangent1End: CGPoint(x: 0.0, y: size.height), tangent2End: CGPoint(x: 0.0, y: size.height - corners.bottomLeft), radius: corners.bottomLeft)
        path.addLine(to: CGPoint(x: 0.0, y: corners.topLeft))
        path.addArc(tangent1End: CGPoint(x: 0.0, y: 0.0), tangent2End: CGPoint(x: corners.topLeft, y: 0.0), radius: corners.topLeft)
        path.closeSubpath()
        return path
    }
}

public final class AyuGramNativeBubbleGlassView: UIView {
    public static var isAvailable: Bool {
        if #available(iOS 26.0, *) {
            return true
        }
        return false
    }

    public static let tailColumn: CGFloat = 6.0
    public static let imageMargin: CGFloat = 2.0

    public static func bodyFrame(imageFrame: CGRect, incoming: Bool) -> CGRect {
        let margin = AyuGramNativeBubbleGlassView.imageMargin
        let tail = AyuGramNativeBubbleGlassView.tailColumn
        let width = max(0.0, imageFrame.width - margin * 2.0 - tail)
        let height = max(0.0, imageFrame.height - margin * 2.0)
        let x = incoming ? imageFrame.minX + margin + tail : imageFrame.minX + margin
        return CGRect(x: x, y: imageFrame.minY + margin, width: width, height: height)
    }

    public static func tint(fillColors: [UIColor], fallback: UIColor) -> UIColor {
        var red: CGFloat = 0.0
        var green: CGFloat = 0.0
        var blue: CGFloat = 0.0
        var count: CGFloat = 0.0
        for color in fillColors {
            var r: CGFloat = 0.0
            var g: CGFloat = 0.0
            var b: CGFloat = 0.0
            var a: CGFloat = 0.0
            if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
                red += r
                green += g
                blue += b
                count += 1.0
            }
        }
        let base: UIColor
        if count > 0.0 {
            base = UIColor(red: red / count, green: green / count, blue: blue / count, alpha: 1.0)
        } else {
            base = fallback.withAlphaComponent(1.0)
        }
        return base.withAlphaComponent(AyuGramBubbleEffects.glassFillAlpha)
    }

    private let effectView: UIVisualEffectView
    private let fallbackTintView: UIView
    private let fallbackMask: CAShapeLayer
    private var currentTinted: Bool?
    private var currentTint: UIColor?
    private var currentDark: Bool?
    private var currentCorners: AyuGramBubbleGlassCorners?

    public override init(frame: CGRect) {
        self.effectView = UIVisualEffectView(effect: nil)
        self.fallbackTintView = UIView()
        self.fallbackMask = CAShapeLayer()
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.effectView.isUserInteractionEnabled = false
        self.fallbackTintView.isUserInteractionEnabled = false
        self.addSubview(self.effectView)
        if !AyuGramNativeBubbleGlassView.isAvailable {
            self.effectView.contentView.addSubview(self.fallbackTintView)
            self.fallbackMask.fillColor = UIColor.black.cgColor
            self.layer.mask = self.fallbackMask
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func update(tint: UIColor, tinted: Bool, isDark: Bool, corners: AyuGramBubbleGlassCorners) {
        let style: UIUserInterfaceStyle = isDark ? .dark : .light
        if self.effectView.overrideUserInterfaceStyle != style {
            self.effectView.overrideUserInterfaceStyle = style
        }
        let effectChanged = self.currentTinted != tinted || self.currentTint != tint || self.currentDark != isDark
        self.currentTinted = tinted
        self.currentTint = tint
        self.currentDark = isDark
        let cornersChanged = self.currentCorners != corners
        self.currentCorners = corners

        if #available(iOS 26.0, *) {
            if effectChanged {
                let effect = UIGlassEffect(style: tinted ? .regular : .clear)
                effect.tintColor = tint
                effect.isInteractive = false
                self.effectView.effect = effect
            }
            if cornersChanged {
                self.applyNativeCorners()
            }
        } else {
            if effectChanged {
                self.effectView.effect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
                self.fallbackTintView.backgroundColor = tint
            }
            if cornersChanged {
                self.setNeedsLayout()
            }
        }
    }

    private func applyNativeCorners() {
        guard let corners = self.currentCorners else {
            return
        }
        if #available(iOS 26.0, *) {
            let clamped = corners.clamped(to: self.bounds.size)
            self.effectView.cornerConfiguration = .corners(
                topLeftRadius: .fixed(clamped.topLeft),
                topRightRadius: .fixed(clamped.topRight),
                bottomLeftRadius: .fixed(clamped.bottomLeft),
                bottomRightRadius: .fixed(clamped.bottomRight)
            )
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        self.effectView.frame = self.bounds
        if AyuGramNativeBubbleGlassView.isAvailable {
            self.applyNativeCorners()
        } else {
            self.fallbackTintView.frame = self.effectView.contentView.bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.fallbackMask.frame = self.bounds
            if let corners = self.currentCorners {
                self.fallbackMask.path = corners.path(size: self.bounds.size)
            }
            CATransaction.commit()
        }
    }
}
