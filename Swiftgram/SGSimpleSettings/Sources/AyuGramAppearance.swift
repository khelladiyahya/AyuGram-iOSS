import Foundation

public enum AyuGramAppearanceScope: Equatable { case chatList, conversation }

public struct AyuGramWallpaperAppearanceSettings: Codable, Equatable {
    public var followsChatList: Bool? = nil
    public var fileName: String?
    public var isVideo: Bool
    public var dim: Float
    public var blur: Float
    public var animateVideo: Bool
}

public struct AyuGramChatListGradient: Codable, Equatable {
    public var name: String?
    public var colors: [UInt32]
    public var angle: Double
    public var animated: Bool
    public var speed: Double? = nil

    public init(name: String? = nil, colors: [UInt32], angle: Double = 135.0, animated: Bool = false) {
        self.name = name
        self.colors = colors
        self.angle = angle
        self.animated = animated
    }

    public var isValid: Bool {
        return self.colors.count >= 2
    }

    public static let maxColors = 4

    public var resolvedSpeed: Double {
        return min(3.0, max(0.25, self.speed ?? 1.0))
    }

    public static let presets: [AyuGramChatListGradient] = [
        AyuGramChatListGradient(name: "Sunset", colors: [0xFF5F6D, 0xFFC371], angle: 135.0),
        AyuGramChatListGradient(name: "Ocean", colors: [0x2193B0, 0x6DD5ED], angle: 160.0),
        AyuGramChatListGradient(name: "Aurora", colors: [0x00C9A7, 0x845EC2, 0x0B1E3F], angle: 180.0),
        AyuGramChatListGradient(name: "Neon", colors: [0xF72585, 0x7209B7, 0x3A0CA3, 0x4361EE], angle: 135.0),
        AyuGramChatListGradient(name: "Mint", colors: [0x43E97B, 0x38F9D7], angle: 120.0),
        AyuGramChatListGradient(name: "Night", colors: [0x0F2027, 0x203A43, 0x2C5364], angle: 180.0),
        AyuGramChatListGradient(name: "Peach", colors: [0xFFDDE1, 0xEE9CA7], angle: 150.0),
        AyuGramChatListGradient(name: "Ember", colors: [0x200122, 0x6F0000], angle: 200.0)
    ]
}

public struct AyuGramAppearanceSettings: Codable, Equatable {
    public var wallpaper: AyuGramWallpaperAppearanceSettings?
    public var fileName: String?
    public var isVideo = false
    public var chatList = true
    public var conversations = true
    public var dim: Float = 0.6
    public var blur: Float = 0.2
    public var rowOpacity: Float = 0.65
    public var animateVideo = true
    public var particles: Bool? = nil
    public var particleKind: Int32? = nil
    public var particleKind2: Int32? = nil
    public var particleAmount: Float? = nil
    public var particleSize: Float? = nil
    public var particleDirection: Double? = nil
    public var particlesInChats: Bool? = nil
    public var seasonal: Bool? = nil
    public var drift: Bool? = nil
    public var fireworks: Bool? = nil
    public var parallax: Bool? = nil
    public var newYear: Bool? = nil
    public var newYearAuto: Bool? = nil
    public var gradient: AyuGramChatListGradient? = nil
    public var gradientEnabled: Bool? = nil
    public var savedGradients: [AyuGramChatListGradient]? = nil
    public var gradientDim: Float? = nil
    public init() {}

    public var activeGradient: AyuGramChatListGradient? {
        guard self.gradientEnabled == true, let gradient = self.gradient, gradient.isValid else {
            return nil
        }
        return gradient
    }

    public var resolvedGradientDim: Float {
        return min(0.9, max(0.0, self.gradientDim ?? 0.2))
    }
}

public struct AyuGramEffectsState: Equatable {
    public var particles: Bool
    public var kind: Int32
    public var secondKind: Int32
    public var amount: Float
    public var size: Float
    public var inChats: Bool
    public var drift: Bool
    public var fireworks: Bool
    public var newYear: Bool
    public var particleDirection: Double? = nil
}

public extension AyuGramAppearanceSettings {
    static let particleKindCount: Int32 = 6

    static func isNewYearSeason(_ date: Date = Date()) -> Bool {
        let components = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else {
            return false
        }
        return (month == 12 && day >= 15) || (month == 1 && day <= 15)
    }

    static func seasonalParticleKind(_ date: Date = Date()) -> Int32 {
        let month = Calendar(identifier: .gregorian).dateComponents([.month], from: date).month ?? 1
        switch month {
        case 3, 4, 5:
            return 2
        case 6, 7, 8:
            return 3
        case 9, 10, 11:
            return 4
        default:
            return 1
        }
    }

    var resolvedParticleDirection: Double? {
        guard let angle = self.particleDirection, angle.isFinite else { return nil }
        let degrees = angle.truncatingRemainder(dividingBy: 360)
        if degrees >= 0 { return degrees }
        let wrapped = degrees + 360
        return wrapped == 360 ? 0 : wrapped
    }

    var effects: AyuGramEffectsState {
        let newYear = self.newYear == true || (self.newYearAuto == true && AyuGramAppearanceSettings.isNewYearSeason())
        var kind = min(AyuGramAppearanceSettings.particleKindCount - 1, max(0, self.particleKind ?? 1))
        if self.seasonal == true {
            kind = AyuGramAppearanceSettings.seasonalParticleKind()
        }
        let amount = min(10.0, max(0.02, self.particleAmount ?? 0.5))
        let size = min(10.0, max(0.1, self.particleSize ?? 1.0))
        return AyuGramEffectsState(particles: newYear || self.particles == true, kind: kind, secondKind: min(AyuGramAppearanceSettings.particleKindCount - 1, max(-1, self.particleKind2 ?? -1)), amount: amount, size: size, inChats: self.particlesInChats ?? true, drift: newYear || self.drift == true, fireworks: newYear || self.fireworks == true, newYear: newYear, particleDirection: self.resolvedParticleDirection)
    }
}

public final class AyuGramAppearance {
    public static let shared = AyuGramAppearance()
    public static let didChange = Notification.Name("AyuGram.Appearance.didChange")
    private let lock = NSLock()
    private let defaults: UserDefaults
    private let customDirectory: URL?
    private var cached: (data: Data?, settings: AyuGramAppearanceSettings)?
    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        self.customDirectory = directory
    }
    private let key = "swiftgram.ayuGram.appearance.v1"
    public var settings: AyuGramAppearanceSettings {
        lock.lock()
        defer { lock.unlock() }
        return read()
    }
    private func read() -> AyuGramAppearanceSettings {
        let data = defaults.data(forKey: key)
        if let cached, cached.data == data {
            return cached.settings
        }
        let value = data.flatMap { try? JSONDecoder().decode(AyuGramAppearanceSettings.self, from: $0) } ?? AyuGramAppearanceSettings()
        cached = (data, value)
        return value
    }
    public func update(_ f: (inout AyuGramAppearanceSettings) -> Void) {
        lock.lock()
        var value = read()
        f(&value)
        value.dim = min(0.9, max(0.2, value.dim))
        value.blur = min(1, max(0, value.blur))
        value.rowOpacity = min(1, max(0.35, value.rowOpacity))
        value.particleDirection = value.resolvedParticleDirection
        if var wallpaper = value.wallpaper {
            wallpaper.dim = min(0.9, max(0.2, wallpaper.dim))
            wallpaper.blur = min(1, max(0, wallpaper.blur))
            value.wallpaper = wallpaper
        }
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }
    private static func resolve(_ settings: AyuGramAppearanceSettings, scope: AyuGramAppearanceScope) -> AyuGramAppearanceSettings {
        var result = settings
        if scope == .conversation, let wallpaper = settings.wallpaper {
            result.fileName = wallpaper.fileName
            result.isVideo = wallpaper.isVideo
            result.dim = wallpaper.dim
            result.blur = wallpaper.blur
            result.animateVideo = wallpaper.animateVideo
        }
        return result
    }
    public func effectiveSettings(for scope: AyuGramAppearanceScope) -> AyuGramAppearanceSettings {
        return Self.resolve(settings, scope: scope)
    }
    public func updateForScope(_ scope: AyuGramAppearanceScope, _ f: (inout AyuGramAppearanceSettings) -> Void) {
        update { settings in
            if scope == .chatList {
                if settings.wallpaper == nil {
                    settings.wallpaper = AyuGramWallpaperAppearanceSettings(followsChatList: false, fileName: settings.fileName, isVideo: settings.isVideo, dim: settings.dim, blur: settings.blur, animateVideo: settings.animateVideo)
                }
                f(&settings)
            } else {
                var value = Self.resolve(settings, scope: scope)
                f(&value)
                settings.conversations = value.conversations
                settings.wallpaper = AyuGramWallpaperAppearanceSettings(followsChatList: false, fileName: value.fileName, isVideo: value.isVideo, dim: value.dim, blur: value.blur, animateVideo: value.animateVideo)
            }
        }
    }
    public var directory: URL {
        customDirectory ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("AyuGramAppearance", isDirectory: true)
    }
    public var mediaURL: URL? { mediaURL(for: .chatList) }
    public func mediaURL(for scope: AyuGramAppearanceScope) -> URL? {
        return mediaURL(fileName: effectiveSettings(for: scope).fileName)
    }
    private func mediaURL(fileName: String?) -> URL? {
        guard let name = fileName, name == URL(fileURLWithPath: name).lastPathComponent, !name.contains("..") else { return nil }
        let url = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    public var effects: AyuGramEffectsState { settings.effects }
    public var showsChatList: Bool {
        let value = effectiveSettings(for: .chatList)
        return value.chatList && (value.activeGradient != nil || mediaURL(fileName: value.fileName) != nil)
    }
    public var showsConversations: Bool {
        let value = effectiveSettings(for: .conversation)
        return value.conversations && mediaURL(fileName: value.fileName) != nil
    }
    public func importMedia(_ url: URL, isVideo: Bool, scope: AyuGramAppearanceScope = .chatList) throws {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let size = values.fileSize, size > 0, size <= 100 * 1024 * 1024 else {
            throw CocoaError(.fileReadTooLarge)
        }
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty, ext.allSatisfy({ $0.isLetter || $0.isNumber }), ext.count <= 8 else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var excluded = directory
        var resources = URLResourceValues()
        resources.isExcludedFromBackup = true
        try? excluded.setResourceValues(resources)
        let name = UUID().uuidString + "." + ext
        let target = directory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: url, to: target)
        let old = mediaURL(for: scope)
        updateForScope(scope) { settings in
            settings.fileName = name
            settings.isVideo = isVideo
            if scope == .chatList {
                settings.gradientEnabled = false
            }
        }
        if let old, old != mediaURL(for: scope == .chatList ? .conversation : .chatList) { try? FileManager.default.removeItem(at: old) }
    }
    public func reset(scope: AyuGramAppearanceScope = .chatList) {
        let old = mediaURL(for: scope)
        update { settings in
            if scope == .chatList {
                let wallpaper = settings.wallpaper ?? AyuGramWallpaperAppearanceSettings(followsChatList: false, fileName: settings.fileName, isVideo: settings.isVideo, dim: settings.dim, blur: settings.blur, animateVideo: settings.animateVideo)
                let conversations = settings.conversations
                let previous = settings
                settings = AyuGramAppearanceSettings()
                settings.wallpaper = wallpaper
                settings.conversations = conversations
                settings.particles = previous.particles
                settings.particleKind = previous.particleKind
                settings.particleKind2 = previous.particleKind2
                settings.particleAmount = previous.particleAmount
                settings.particleSize = previous.particleSize
                settings.particleDirection = previous.particleDirection
                settings.particlesInChats = previous.particlesInChats
                settings.seasonal = previous.seasonal
                settings.drift = previous.drift
                settings.fireworks = previous.fireworks
                settings.parallax = previous.parallax
                settings.newYear = previous.newYear
                settings.newYearAuto = previous.newYearAuto
                settings.savedGradients = previous.savedGradients
            } else {
                settings.wallpaper = AyuGramWallpaperAppearanceSettings(followsChatList: false, fileName: nil, isVideo: false, dim: 0.6, blur: 0.2, animateVideo: true)
                settings.conversations = true
            }
        }
        if let old, old != mediaURL(for: scope == .chatList ? .conversation : .chatList) { try? FileManager.default.removeItem(at: old) }
    }
}
