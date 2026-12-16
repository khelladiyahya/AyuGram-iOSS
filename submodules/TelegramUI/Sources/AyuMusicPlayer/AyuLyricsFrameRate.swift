import Foundation
import UIKit
import Display

enum AyuLyricsFrameRate {
    static var targetFps: Float {
        let screenMax = Float(max(30, UIScreen.main.maximumFramesPerSecond))
        let target: Float
        switch ProcessInfo.processInfo.thermalState {
        case .critical:
            target = 30.0
        case .serious:
            target = 60.0
        default:
            target = 120.0
        }
        return min(target, screenMax)
    }

    static var range: CAFrameRateRange {
        let fps = AyuLyricsFrameRate.targetFps
        if fps > 60.0 {
            return CAFrameRateRange(minimum: 80.0, maximum: fps, preferred: fps)
        }
        return CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
    }

    static func observe(_ handler: @escaping () -> Void) -> [NSObjectProtocol] {
        return AyuGramThermalBudget.observe(handler)
    }
}
