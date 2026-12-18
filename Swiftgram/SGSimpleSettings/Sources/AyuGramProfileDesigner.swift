import Foundation

public struct AyuGramProfileLayoutPreset: Equatable {
    public let id: String
    public let titleKey: String
    public let fallbackTitle: String
    public let layout: [String: AyuGramProfileLayoutItem]

    public init(id: String, titleKey: String, fallbackTitle: String, layout: [String: AyuGramProfileLayoutItem]) {
        self.id = id
        self.titleKey = titleKey
        self.fallbackTitle = fallbackTitle
        self.layout = layout
    }

    public func applying(to current: [String: AyuGramProfileLayoutItem]) -> [String: AyuGramProfileLayoutItem] {
        return self.layout.filter { !$0.value.isIdentity }.merging(current.filter { AyuGramProfileDesigner.isSticker($0.key) }) { _, sticker in sticker }
    }
}

public struct AyuGramProfileStickerPreview: Equatable {
    public let url: URL
    public let isVideo: Bool
    public let mime: String
    public let width: Int
    public let height: Int

    public var aspect: Double {
        return self.width > 0 && self.height > 0 ? Double(self.width) / Double(self.height) : 1.0
    }

    fileprivate init(source: URL, isVideo: Bool, mime: String, width: Int, height: Int) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ayu-draft-" + UUID().uuidString + (isVideo ? ".mp4" : ".jpg"))
        try FileManager.default.moveItem(at: source, to: url)
        self.url = url
        self.isVideo = isVideo
        self.mime = mime
        self.width = width
        self.height = height
    }
}

public enum AyuGramViewerVisibility: Equatable {
    case everyone
    case contacts
    case nobody
}

public struct AyuGramViewerPrivacy: Equatable {
    public var phone: AyuGramViewerVisibility
    public var birthday: AyuGramViewerVisibility
    public var bio: AyuGramViewerVisibility

    public init(phone: AyuGramViewerVisibility, birthday: AyuGramViewerVisibility, bio: AyuGramViewerVisibility) {
        self.phone = phone
        self.birthday = birthday
        self.bio = bio
    }
}

public final class AyuGramProfileDesigner {
    public static let shared = AyuGramProfileDesigner()
    public static let didChange = Notification.Name("AyuGram.ProfileDesigner.didChange")

    public static let presets: [AyuGramProfileLayoutPreset] = [
        AyuGramProfileLayoutPreset(
            id: "classic",
            titleKey: "Ayu.Designer.Preset.Classic",
            fallbackTitle: "Classic",
            layout: [:]
        ),
        AyuGramProfileLayoutPreset(
            id: "bottom_center",
            titleKey: "Ayu.Designer.Preset.BottomCenter",
            fallbackTitle: "Bottom Center",
            layout: [
                "avatar": AyuGramProfileLayoutItem(x: 0.0, y: 0.14, scale: 1.05, alpha: 1.0, hidden: false),
                "title": AyuGramProfileLayoutItem(x: 0.0, y: 0.14, scale: 1.0, alpha: 1.0, hidden: false),
                "status": AyuGramProfileLayoutItem(x: 0.0, y: 0.14, scale: 1.0, alpha: 0.9, hidden: false),
                "buttons": AyuGramProfileLayoutItem(x: 0.0, y: 0.12, scale: 0.92, alpha: 1.0, hidden: false),
                "bubbles": AyuGramProfileLayoutItem(x: 0.0, y: 0.14, scale: 1.0, alpha: 1.0, hidden: false)
            ]
        ),
        AyuGramProfileLayoutPreset(
            id: "compact",
            titleKey: "Ayu.Designer.Preset.Compact",
            fallbackTitle: "Compact",
            layout: [
                "avatar": AyuGramProfileLayoutItem(x: 0.0, y: -0.06, scale: 0.78, alpha: 1.0, hidden: false),
                "title": AyuGramProfileLayoutItem(x: 0.0, y: -0.10, scale: 0.90, alpha: 1.0, hidden: false),
                "status": AyuGramProfileLayoutItem(x: 0.0, y: -0.11, scale: 0.90, alpha: 0.9, hidden: false),
                "buttons": AyuGramProfileLayoutItem(x: 0.0, y: -0.10, scale: 0.85, alpha: 1.0, hidden: false),
                "bubbles": AyuGramProfileLayoutItem(x: 0.0, y: -0.06, scale: 0.85, alpha: 1.0, hidden: false)
            ]
        ),
        AyuGramProfileLayoutPreset(
            id: "avatar_only",
            titleKey: "Ayu.Designer.Preset.AvatarOnly",
            fallbackTitle: "Avatar Only",
            layout: [
                "avatar": AyuGramProfileLayoutItem(x: 0.0, y: 0.06, scale: 1.35, alpha: 1.0, hidden: false),
                "title": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "status": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "server": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "balance": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "music": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "bubbles": AyuGramProfileLayoutItem(x: 0.0, y: 0.0, scale: 1.0, alpha: 0.0, hidden: true),
                "buttons": AyuGramProfileLayoutItem(x: 0.0, y: 0.06, scale: 0.85, alpha: 0.85, hidden: false)
            ]
        ),
        AyuGramProfileLayoutPreset(
            id: "gift_showcase",
            titleKey: "Ayu.Designer.Preset.GiftShowcase",
            fallbackTitle: "Gift Showcase",
            layout: [
                "avatar": AyuGramProfileLayoutItem(x: 0.0, y: 0.02, scale: 0.92, alpha: 1.0, hidden: false),
                "bubbles": AyuGramProfileLayoutItem(x: 0.0, y: 0.02, scale: 1.35, alpha: 1.0, hidden: false),
                "title": AyuGramProfileLayoutItem(x: 0.0, y: 0.10, scale: 1.0, alpha: 1.0, hidden: false),
                "status": AyuGramProfileLayoutItem(x: 0.0, y: 0.10, scale: 0.95, alpha: 0.9, hidden: false),
                "buttons": AyuGramProfileLayoutItem(x: 0.0, y: 0.10, scale: 0.90, alpha: 1.0, hidden: false)
            ]
        )
    ]

    public private(set) var activePeerId: Int64?
    public private(set) var blurFromAvatar = false
    private var originalBlurFromAvatar = false
    private var originalBackground: AyuGramProfileBackground?
    public private(set) var draft: [String: AyuGramProfileLayoutItem] = [:]
    public private(set) var original: [String: AyuGramProfileLayoutItem] = [:]
    public private(set) var stickerPreviews: [String: AyuGramProfileStickerPreview] = [:]
    public private(set) var removedStickers: Set<String> = []
    private var publishedSlots: Set<String> = []
    public private(set) var sessionId = UUID()
    public private(set) var saving = false
    public private(set) var hasPublishedMedia = false
    public private(set) var viewerIsContact = false
    public private(set) var viewerPrivacy: AyuGramViewerPrivacy?
    public private(set) var viewerRevision = 0
    private var viewerPrivacySession: UUID?
    public var selected: String? {
        didSet {
            if oldValue != self.selected {
                self.notify()
            }
        }
    }

    private init() {
    }

    private func notify() {
        NotificationCenter.default.post(name: AyuGramProfileDesigner.didChange, object: nil)
    }

    public func isActive(peerId: Int64) -> Bool {
        return self.activePeerId == peerId
    }

    public func begin(peerId: Int64, layout: [String: AyuGramProfileLayoutItem], blurFromAvatar: Bool = false, background: AyuGramProfileBackground? = nil, stickerSlots: Set<String> = []) {
        if let previous = self.activePeerId {
            AyuGramProfileRelay.shared.setAvatarBlurPreview(rawId: previous, enabled: nil)
        }
        self.clearPreviews()
        self.sessionId = UUID()
        self.saving = false
        self.hasPublishedMedia = false
        self.publishedSlots = stickerSlots
        self.activePeerId = peerId
        self.blurFromAvatar = blurFromAvatar
        self.originalBlurFromAvatar = blurFromAvatar
        self.originalBackground = background
        self.draft = layout
        self.original = layout
        self.selected = nil
        self.removedStickers = []
        self.viewerIsContact = false
        self.viewerPrivacy = nil
        self.viewerPrivacySession = nil
        self.viewerRevision += 1
        self.notify()
    }

    public func setViewerIsContact(_ isContact: Bool) {
        guard self.activePeerId != nil, self.viewerIsContact != isContact else {
            return
        }
        self.viewerIsContact = isContact
        self.viewerRevision += 1
        self.notify()
    }

    public func claimViewerPrivacyRequest() -> UUID? {
        guard self.activePeerId != nil, self.viewerPrivacy == nil, self.viewerPrivacySession != self.sessionId else {
            return nil
        }
        self.viewerPrivacySession = self.sessionId
        return self.sessionId
    }

    public func setViewerPrivacy(_ privacy: AyuGramViewerPrivacy, session: UUID) {
        guard session == self.sessionId, self.activePeerId != nil, self.viewerPrivacy != privacy else {
            return
        }
        self.viewerPrivacy = privacy
        self.viewerRevision += 1
        self.notify()
    }

    public func viewerSees(_ visibility: AyuGramViewerVisibility?) -> Bool {
        switch visibility {
        case nil, .some(.everyone):
            return true
        case .some(.contacts):
            return self.viewerIsContact
        case .some(.nobody):
            return false
        }
    }

    public func setBlurFromAvatar(_ enabled: Bool) {
        guard !self.saving, let peerId = self.activePeerId, self.blurFromAvatar != enabled else {
            return
        }
        self.blurFromAvatar = enabled
        AyuGramProfileRelay.shared.setAvatarBlurPreview(rawId: peerId, enabled: enabled, background: self.originalBackground)
        self.notify()
    }

    public func end() {
        if let peerId = self.activePeerId {
            AyuGramProfileRelay.shared.setAvatarBlurPreview(rawId: peerId, enabled: nil)
        }
        self.clearPreviews()
        self.sessionId = UUID()
        self.saving = false
        self.hasPublishedMedia = false
        self.publishedSlots = []
        self.activePeerId = nil
        self.originalBackground = nil
        self.blurFromAvatar = false
        self.originalBlurFromAvatar = false
        self.draft = [:]
        self.original = [:]
        self.selected = nil
        self.removedStickers = []
        self.viewerIsContact = false
        self.viewerPrivacy = nil
        self.viewerPrivacySession = nil
        self.viewerRevision += 1
        self.notify()
    }

    public var hasChanges: Bool {
        return self.blurFromAvatar != self.originalBlurFromAvatar || self.draft != self.original || !self.removedStickers.isEmpty || !self.stickerPreviews.isEmpty || self.hasPublishedMedia
    }

    public static func isSticker(_ element: String) -> Bool {
        return AyuGramProfileLayoutItem.stickerSlots.contains(element)
    }

    public static func resetStyle(_ style: AyuGramProfileStyle) -> AyuGramProfileStyle {
        let stickers = (style.layout ?? [:]).filter { Self.isSticker($0.key) }
        var result = AyuGramProfileStyle.standard
        result.layout = stickers.isEmpty ? nil : stickers
        return result
    }

    public func freeStickerSlot() -> String? {
        let taken = self.publishedSlots.subtracting(self.removedStickers).union(self.stickerPreviews.keys)
        return AyuGramProfileLayoutItem.stickerSlots.first(where: { !taken.contains($0) })
    }

    private func clearPreviews() {
        for preview in self.stickerPreviews.values {
            try? FileManager.default.removeItem(at: preview.url)
        }
        self.stickerPreviews.removeAll()
    }

    public func stageSticker(slot: String, file: URL, isVideo: Bool, mime: String, width: Int, height: Int) -> Bool {
        guard !self.saving, self.activePeerId != nil, Self.isSticker(slot), self.stickerPreviews[slot] == nil, !self.publishedSlots.contains(slot) || self.removedStickers.contains(slot),
              let preview = try? AyuGramProfileStickerPreview(source: file, isVideo: isVideo, mime: mime, width: width, height: height) else {
            return false
        }
        self.removedStickers.remove(slot)
        self.stickerPreviews[slot] = preview
        let index = Double(AyuGramProfileLayoutItem.stickerSlots.firstIndex(of: slot) ?? 0)
        self.draft[slot] = AyuGramProfileLayoutItem(x: -0.2 + 0.08 * index, y: 0.55 + 0.06 * index, scale: 1.0, alpha: 1.0, hidden: false)
        self.selected = slot
        self.notify()
        return true
    }

    public func removeSticker(_ slot: String) {
        guard !self.saving, Self.isSticker(slot) else {
            return
        }
        if let preview = self.stickerPreviews.removeValue(forKey: slot) {
            try? FileManager.default.removeItem(at: preview.url)
        }
        if self.publishedSlots.contains(slot) {
            self.removedStickers.insert(slot)
        }
        self.draft.removeValue(forKey: slot)
        if self.selected == slot {
            self.selected = nil
        }
        self.notify()
    }

    public func save(accountId: Int64, baseStyle: AyuGramProfileStyle, progress: @escaping (Double) -> Void, completion: @escaping (Bool) -> Void) {
        guard self.activePeerId == accountId, !self.saving else {
            completion(false)
            return
        }
        self.saving = true
        let session = self.sessionId
        var style = baseStyle
        let layout = self.draft.filter { AyuGramProfileLayoutItem.elements.contains($0.key) && !$0.value.isIdentity && !self.removedStickers.contains($0.key) }
        style.layout = layout.isEmpty ? nil : layout
        style.usesAvatarBlur = self.blurFromAvatar
        var patch = AyuGramProfilePatch(style: style.isStandard ? .clear : .set(style))
        patch.removedStickers = self.removedStickers
        let uploads = self.stickerPreviews.keys.sorted()
        func finish(_ success: Bool) {
            guard session == self.sessionId else { return }
            self.saving = false
            if success {
                self.publishedSlots.subtract(self.removedStickers)
                self.markSaved()
            }
            completion(success)
        }
        func upload(_ index: Int) {
            guard session == self.sessionId else { return }
            if index == uploads.count {
                AyuGramProfileRelay.shared.updateOwn(accountId: accountId, patch: patch, completion: { result in
                    if case let .success(own) = result, own.verified, patch.removedStickers.isDisjoint(with: own.entry.stickers.keys),
                       AyuGramProfileLayoutItem.stickerSlots.allSatisfy({ layout[$0]?.cornerRadius == own.entry.style?.layout?[$0]?.cornerRadius }) {
                        finish(true)
                    } else {
                        finish(false)
                    }
                })
                return
            }
            let key = uploads[index]
            guard let slot = AyuGramProfileMediaSlot(rawValue: key), slot.isSticker, let preview = self.stickerPreviews[key] else {
                finish(false)
                return
            }
            AyuGramProfileRelay.shared.uploadBackground(accountId: accountId, slot: slot, file: preview.url, mime: preview.mime, width: preview.width, height: preview.height, progress: { value in
                if session == self.sessionId && self.saving {
                    progress((Double(index) + value) / Double(uploads.count))
                }
            }, completion: { result in
                guard session == self.sessionId else { return }
                guard case let .success(own) = result, own.verified, own.entry.stickers[key] != nil else {
                    finish(false)
                    return
                }
                self.hasPublishedMedia = true
                self.publishedSlots.insert(key)
                self.stickerPreviews.removeValue(forKey: key)
                try? FileManager.default.removeItem(at: preview.url)
                self.notify()
                upload(index + 1)
            })
        }
        upload(0)
    }

    public func item(_ element: String) -> AyuGramProfileLayoutItem {
        return self.draft[element] ?? .identity
    }

    public func update(_ element: String, _ transform: (inout AyuGramProfileLayoutItem) -> Void) {
        guard !self.saving else { return }
        var item = self.item(element)
        transform(&item)
        let normalized = item.normalized(for: element)
        if normalized.isIdentity {
            self.draft.removeValue(forKey: element)
        } else {
            self.draft[element] = normalized
        }
        self.notify()
    }

    public func applyPreset(_ preset: AyuGramProfileLayoutPreset) {
        guard !self.saving else { return }
        self.draft = preset.applying(to: self.draft)
        self.selected = nil
        self.notify()
    }

    public func applyPreset(id: String) {
        guard let preset = AyuGramProfileDesigner.presets.first(where: { $0.id == id }) else {
            return
        }
        self.applyPreset(preset)
    }

    private func markSaved() {
        self.original = self.draft
        self.originalBlurFromAvatar = self.blurFromAvatar
        self.removedStickers = []
        self.hasPublishedMedia = false
        self.notify()
    }

    public func revert() {
        guard !self.saving else { return }
        self.clearPreviews()
        self.draft = self.original
        self.setBlurFromAvatar(self.originalBlurFromAvatar)
        self.selected = nil
        self.removedStickers = []
        self.notify()
    }

    public func reset(_ element: String) {
        guard !self.saving else { return }
        self.draft.removeValue(forKey: element)
        self.notify()
    }

    public func resetAll() {
        guard !self.saving else { return }
        self.draft = self.draft.filter { AyuGramProfileDesigner.isSticker($0.key) }
        self.setBlurFromAvatar(false)
        self.notify()
    }
}
