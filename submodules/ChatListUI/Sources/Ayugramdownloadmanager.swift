import Foundation
import UIKit
import Photos
import Postbox
import TelegramCore
import SwiftSignalKit
import AccountContext
import Display
import FetchManagerImpl

private let ayuDownloadsIconOn: UIImage? = {
    guard let symbol = UIImage(systemName: "arrow.down.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19.0, weight: .regular)) else {
        return nil
    }
    let image = generateImage(CGSize(width: 30.0, height: 30.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        UIGraphicsPushContext(context)
        let rect = CGRect(
            x: floor((size.width - symbol.size.width) * 0.5),
            y: floor((size.height - symbol.size.height) * 0.5),
            width: symbol.size.width,
            height: symbol.size.height
        )
        symbol.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: rect)
        UIGraphicsPopContext()
    })
    return image?.withRenderingMode(.alwaysTemplate)
}()

private let ayuDownloadsIconOff: UIImage? = {
    guard let symbol = UIImage(systemName: "arrow.down.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19.0, weight: .regular)) else {
        return nil
    }
    let image = generateImage(CGSize(width: 30.0, height: 30.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        UIGraphicsPushContext(context)
        let rect = CGRect(
            x: floor((size.width - symbol.size.width) * 0.5),
            y: floor((size.height - symbol.size.height) * 0.5),
            width: symbol.size.width,
            height: symbol.size.height
        )
        symbol.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: rect)
        UIGraphicsPopContext()
    })
    return image?.withRenderingMode(.alwaysTemplate)
}()

func ayuGramDownloadsButtonIcon(autoSaveEnabled: Bool) -> UIImage {
    return (autoSaveEnabled ? ayuDownloadsIconOn : ayuDownloadsIconOff) ?? UIImage()
}

private final class AyuDynamicIslandPillView: UIView {
    private let blurBackground = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressFillWidthConstraint: NSLayoutConstraint?

    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.layer.cornerRadius = 22.0
        self.layer.cornerCurve = .continuous
        self.clipsToBounds = true
        self.backgroundColor = UIColor.black.withAlphaComponent(0.92)
        self.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        self.layer.borderWidth = 0.5

        self.blurBackground.translatesAutoresizingMaskIntoConstraints = false
        self.blurBackground.alpha = 0.35
        self.addSubview(self.blurBackground)

        self.iconView.translatesAutoresizingMaskIntoConstraints = false
        self.iconView.contentMode = .scaleAspectFit
        self.iconView.tintColor = UIColor.systemOrange
        self.addSubview(self.iconView)

        self.titleLabel.translatesAutoresizingMaskIntoConstraints = false
        self.titleLabel.font = UIFont.systemFont(ofSize: 12.0, weight: .semibold)
        self.titleLabel.textColor = .white
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.addSubview(self.titleLabel)

        self.detailLabel.translatesAutoresizingMaskIntoConstraints = false
        self.detailLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .medium)
        self.detailLabel.textColor = UIColor.white.withAlphaComponent(0.82)
        self.detailLabel.lineBreakMode = .byTruncatingTail
        self.addSubview(self.detailLabel)

        self.progressTrack.translatesAutoresizingMaskIntoConstraints = false
        self.progressTrack.backgroundColor = UIColor.white.withAlphaComponent(0.16)
        self.progressTrack.layer.cornerRadius = 1.5
        self.progressTrack.clipsToBounds = true
        self.addSubview(self.progressTrack)

        self.progressFill.translatesAutoresizingMaskIntoConstraints = false
        self.progressFill.backgroundColor = UIColor.systemOrange
        self.progressFill.layer.cornerRadius = 1.5
        self.progressTrack.addSubview(self.progressFill)

        let widthConstraint = self.progressFill.widthAnchor.constraint(equalToConstant: 0.0)
        self.progressFillWidthConstraint = widthConstraint

        NSLayoutConstraint.activate([
            self.blurBackground.topAnchor.constraint(equalTo: self.topAnchor),
            self.blurBackground.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            self.blurBackground.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            self.blurBackground.trailingAnchor.constraint(equalTo: self.trailingAnchor),

            self.iconView.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 12.0),
            self.iconView.centerYAnchor.constraint(equalTo: self.centerYAnchor, constant: -1.5),
            self.iconView.widthAnchor.constraint(equalToConstant: 20.0),
            self.iconView.heightAnchor.constraint(equalToConstant: 20.0),

            self.titleLabel.topAnchor.constraint(equalTo: self.topAnchor, constant: 7.0),
            self.titleLabel.leadingAnchor.constraint(equalTo: self.iconView.trailingAnchor, constant: 9.0),
            self.titleLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -14.0),

            self.detailLabel.topAnchor.constraint(equalTo: self.titleLabel.bottomAnchor, constant: 1.0),
            self.detailLabel.leadingAnchor.constraint(equalTo: self.titleLabel.leadingAnchor),
            self.detailLabel.trailingAnchor.constraint(equalTo: self.titleLabel.trailingAnchor),

            self.progressTrack.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 14.0),
            self.progressTrack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -14.0),
            self.progressTrack.bottomAnchor.constraint(equalTo: self.bottomAnchor, constant: -4.0),
            self.progressTrack.heightAnchor.constraint(equalToConstant: 3.0),

            self.progressFill.leadingAnchor.constraint(equalTo: self.progressTrack.leadingAnchor),
            self.progressFill.topAnchor.constraint(equalTo: self.progressTrack.topAnchor),
            self.progressFill.bottomAnchor.constraint(equalTo: self.progressTrack.bottomAnchor),
            widthConstraint
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(self.handleTap))
        self.addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleTap() {
        self.onTap?()
    }

    func configure(iconName: String, accentColor: UIColor, title: String, detail: String, progress: Double?) {
        self.iconView.image = UIImage(systemName: iconName)
        self.iconView.tintColor = accentColor
        self.titleLabel.text = title
        self.detailLabel.text = detail
        self.progressFill.backgroundColor = accentColor

        if let progress = progress {
            self.progressTrack.isHidden = false
            let clamped = max(0.0, min(1.0, progress))
            let trackWidth = max(0.0, self.bounds.width - 28.0)
            self.progressFillWidthConstraint?.constant = trackWidth * CGFloat(clamped)
        } else {
            self.progressTrack.isHidden = true
            self.progressFillWidthConstraint?.constant = 0.0
        }
    }
}

final class AyuGramDownloadManager {
    static let shared = AyuGramDownloadManager()

    private let enabledKey = "ayugram_autosave_enabled_v1"
    private let exportedIdsKey = "ayugram_autosave_exported_ids_v1"
    private let albumTitle = "Telegram Downloads"

    private weak var currentContext: AccountContext?
    private var attachedAccountId: AccountRecordId?
    private var openDownloadsAction: (() -> Void)?

    private var recentDownloadsDisposable: Disposable?
    private var activeProgressDisposable: Disposable?
    private var periodicTimer: SwiftSignalKit.Timer?
    private var hidePillTimer: SwiftSignalKit.Timer?
    private var activeObserver: NSObjectProtocol?

    private var latestRecentItems: [RenderedRecentDownloadItem] = []
    private var exportedIds: Set<String> = []
    private var inFlightIds: Set<String> = []
    private var exportDisposables: [String: Disposable] = [:]

    private var pillView: AyuDynamicIslandPillView?
    private var wasDownloading: Bool = false
    private var lastSampleTime: CFTimeInterval = 0.0
    private var lastSampleBytes: Double = 0.0
    private var smoothedBytesPerSec: Double = 0.0
    private var lastPillUpdateTime: CFTimeInterval = 0.0

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter
    }()

    var isAutoSaveEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: self.enabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: self.enabledKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: self.enabledKey)
        }
    }

    private init() {
        if let saved = UserDefaults.standard.stringArray(forKey: self.exportedIdsKey) {
            self.exportedIds = Set(saved)
        }
        self.activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.processPendingItems()
        }
    }

    deinit {
        if let observer = self.activeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        self.recentDownloadsDisposable?.dispose()
        self.activeProgressDisposable?.dispose()
        self.periodicTimer?.invalidate()
        self.hidePillTimer?.invalidate()
        for (_, d) in self.exportDisposables {
            d.dispose()
        }
        self.exportDisposables.removeAll()
    }

    func attach(context: AccountContext, openDownloads: @escaping () -> Void) {
        self.openDownloadsAction = openDownloads
        self.pillView?.onTap = openDownloads

        if self.attachedAccountId == context.account.id, self.currentContext != nil {
            return
        }

        self.currentContext = context
        self.attachedAccountId = context.account.id

        self.recentDownloadsDisposable?.dispose()
        self.recentDownloadsDisposable = (recentDownloadItems(postbox: context.account.postbox)
        |> deliverOnMainQueue).start(next: { [weak self] items in
            guard let self = self else {
                return
            }
            self.latestRecentItems = items
            self.processPendingItems()
        })

        self.startProgressObserver(context: context)

        self.periodicTimer?.invalidate()
        self.periodicTimer = SwiftSignalKit.Timer(timeout: 60.0, repeat: true, completion: { [weak self] in
            self?.processPendingItems()
        }, queue: .mainQueue())
        self.periodicTimer?.start()
    }

    func toggleAutoSave() {
        let newValue = !self.isAutoSaveEnabled
        self.isAutoSaveEnabled = newValue
        if newValue {
            self.showTemporaryPill(
                iconName: "checkmark.circle.fill",
                color: .systemGreen,
                title: "Auto-Save Galerie : Activé",
                detail: "Vérification des téléchargements en cours…"
            )
            self.processPendingItems()
        } else {
            self.showTemporaryPill(
                iconName: "pause.circle.fill",
                color: .systemGray,
                title: "Auto-Save Galerie : Désactivé",
                detail: "Appui long sur l'icône pour réactiver"
            )
        }
    }

    private func saveExportedIds() {
        let trimmed = Array(self.exportedIds.suffix(2000))
        UserDefaults.standard.set(trimmed, forKey: self.exportedIdsKey)
    }

    private func extractMediaResource(from message: Message) -> (resource: TelegramMediaResource, isVideo: Bool, pathExtension: String)? {
        for media in message.media {
            if let file = media as? TelegramMediaFile {
                let isVideoFile = (file.isVideo || file.mimeType.hasPrefix("video/")) && !file.isAnimated && !file.isSticker
                if isVideoFile {
                    let ext = ((file.fileName ?? "") as NSString).pathExtension
                    return (file.resource, true, ext.isEmpty ? "mp4" : ext)
                }
            } else if let image = media as? TelegramMediaImage {
                if let representation = largestImageRepresentation(image.representations) {
                    return (representation.resource, false, "jpg")
                }
            }
        }
        return nil
    }

    private func processPendingItems() {
        guard self.isAutoSaveEnabled, let context = self.currentContext else {
            return
        }

        for item in self.latestRecentItems {
            guard let extracted = self.extractMediaResource(from: item.message) else {
                continue
            }
            let resourceKey = extracted.resource.id.stringRepresentation
            if self.exportedIds.contains(resourceKey) || self.inFlightIds.contains(resourceKey) {
                continue
            }

            self.inFlightIds.insert(resourceKey)
            let disposable = (context.engine.resources.data(
                resource: EngineMediaResource(extracted.resource),
                pathExtension: extracted.pathExtension,
                waitUntilFetchStatus: false
            )
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self] data in
                guard let self = self else {
                    return
                }
                self.exportDisposables.removeValue(forKey: resourceKey)?.dispose()
                guard data.isComplete else {
                    self.inFlightIds.remove(resourceKey)
                    return
                }
                self.exportToPhotos(
                    sourcePath: data.path,
                    isVideo: extracted.isVideo,
                    pathExtension: extracted.pathExtension,
                    resourceKey: resourceKey
                )
            })
            self.exportDisposables[resourceKey] = disposable
        }
    }

    private func exportToPhotos(sourcePath: String, isVideo: Bool, pathExtension: String, resourceKey: String) {
        let performExport: (Bool) -> Void = { [weak self] canManageAlbums in
            guard let self = self else {
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let tempURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("ayu_" + UUID().uuidString + "." + pathExtension)

                let finish: (Bool) -> Void = { success in
                    try? FileManager.default.removeItem(at: tempURL)
                    DispatchQueue.main.async {
                        self.inFlightIds.remove(resourceKey)
                        if success {
                            self.exportedIds.insert(resourceKey)
                            self.saveExportedIds()
                        }
                    }
                }

                let sourceURL = URL(fileURLWithPath: sourcePath)
                if isVideo {
                    if (try? FileManager.default.linkItem(at: sourceURL, to: tempURL)) == nil {
                        if (try? FileManager.default.copyItem(at: sourceURL, to: tempURL)) == nil {
                            finish(false)
                            return
                        }
                    }
                }

                let imageData: Data? = isVideo ? nil : (try? Data(contentsOf: sourceURL))
                if !isVideo && (imageData == nil || imageData?.isEmpty == true) {
                    finish(false)
                    return
                }

                var targetAlbum: PHAssetCollection?
                if canManageAlbums {
                    targetAlbum = self.fetchOrCreateAlbum(named: self.albumTitle)
                }

                PHPhotoLibrary.shared().performChanges({
                    let request = PHAssetCreationRequest.forAsset()
                    if isVideo {
                        request.addResource(with: .video, fileURL: tempURL, options: nil)
                    } else if let data = imageData {
                        request.addResource(with: .photo, data: data, options: nil)
                    }
                    if let album = targetAlbum,
                       let placeholder = request.placeholderForCreatedAsset,
                       let albumChange = PHAssetCollectionChangeRequest(for: album) {
                        albumChange.addAssets([placeholder] as NSArray)
                    }
                }, completionHandler: { success, _ in
                    finish(success)
                })
            }
        }

        let currentStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch currentStatus {
        case .authorized, .limited:
            performExport(currentStatus == .authorized)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    performExport(newStatus == .authorized)
                } else {
                    DispatchQueue.main.async {
                        self.inFlightIds.remove(resourceKey)
                    }
                }
            }
        default:
            self.inFlightIds.remove(resourceKey)
        }
    }

    private func fetchOrCreateAlbum(named title: String) -> PHAssetCollection? {
        let fetchOptions = PHFetchOptions()
        fetchOptions.predicate = NSPredicate(format: "title = %@", title)
        if let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions).firstObject {
            return existing
        }
        var createdId: String?
        try? PHPhotoLibrary.shared().performChangesAndWait {
            let createRequest = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            createdId = createRequest.placeholderForCreatedAssetCollection.localIdentifier
        }
        guard let id = createdId else {
            return nil
        }
        return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }

    private func startProgressObserver(context: AccountContext) {
        self.activeProgressDisposable?.dispose()
        guard let fetchManager = context.fetchManager as? FetchManagerImpl else {
            return
        }

        let progressSignal = Signal<(count: Int, downloaded: Double, total: Double), NoError> { subscriber in
            let queue = Queue()
            final class ProgressHolder {
                final class ItemState {
                    var entry: FetchManagerEntrySummary
                    var statusDisposable: Disposable?
                    var progress: Double = 0.0

                    init(entry: FetchManagerEntrySummary) {
                        self.entry = entry
                    }

                    deinit {
                        self.statusDisposable?.dispose()
                    }
                }

                let queue: Queue
                var items: [FetchManagerLocationEntryId: ItemState] = [:]
                let output = Promise<(count: Int, downloaded: Double, total: Double)>()

                init(queue: Queue) {
                    self.queue = queue
                }

                func update(engine: TelegramEngine, entries: [FetchManagerEntrySummary]) {
                    let activeIds = Set(entries.map { $0.id })
                    for key in Array(self.items.keys) {
                        if !activeIds.contains(key) {
                            self.items.removeValue(forKey: key)
                        }
                    }

                    for entry in entries {
                        let item: ItemState
                        if let existing = self.items[entry.id] {
                            item = existing
                            item.entry = entry
                        } else {
                            item = ItemState(entry: entry)
                            self.items[entry.id] = item
                            item.statusDisposable = (engine.resources.status(resource: EngineMediaResource(entry.resourceReference.resource))
                            |> deliverOn(self.queue)).start(next: { [weak self, weak item] status in
                                guard let self = self, let item = item else {
                                    return
                                }
                                let p: Double
                                switch status {
                                case .Local:
                                    p = 1.0
                                case .Remote:
                                    p = 0.0
                                case let .Fetching(_, value):
                                    p = Double(value)
                                case let .Paused(value):
                                    p = Double(value)
                                }
                                item.progress = p
                                self.emit()
                            })
                        }
                    }
                    self.emit()
                }

                func emit() {
                    if self.items.isEmpty {
                        self.output.set(.single((0, 0.0, 0.0)))
                        return
                    }
                    var totalBytes: Double = 0.0
                    var downloadedBytes: Double = 0.0
                    for (_, item) in self.items {
                        let size = Double(item.entry.resourceReference.resource.size ?? 0)
                        totalBytes += size
                        downloadedBytes += size * item.progress
                    }
                    self.output.set(.single((self.items.count, downloadedBytes, totalBytes)))
                }
            }

            let holder = QueueLocalObject<ProgressHolder>(queue: queue, generate: {
                return ProgressHolder(queue: queue)
            })
            let entriesDisposable = fetchManager.entriesSummary.start(next: { entries in
                holder.with { h in
                    h.update(engine: context.engine, entries: entries)
                }
            })
            let outputDisposable = MetaDisposable()
            holder.with { h in
                outputDisposable.set(h.output.get().start(next: { value in
                    subscriber.putNext(value)
                }))
            }
            return ActionDisposable {
                entriesDisposable.dispose()
                outputDisposable.dispose()
            }
        }

        self.activeProgressDisposable = (progressSignal
        |> deliverOnMainQueue).start(next: { [weak self] info in
            self?.handleProgressUpdate(count: info.count, downloaded: info.downloaded, total: info.total)
        })
    }

    private func handleProgressUpdate(count: Int, downloaded: Double, total: Double) {
        if count > 0 {
            let now = CACurrentMediaTime()
            if self.wasDownloading && (now - self.lastPillUpdateTime) < 0.25 && downloaded < total {
                return
            }
            self.lastPillUpdateTime = now
            self.wasDownloading = true
            self.hidePillTimer?.invalidate()
            self.hidePillTimer = nil
            if self.lastSampleTime > 0.0 {
                let dt = now - self.lastSampleTime
                let db = downloaded - self.lastSampleBytes
                if dt >= 0.35 && db > 0.0 {
                    let instantSpeed = db / dt
                    if self.smoothedBytesPerSec <= 0.0 {
                        self.smoothedBytesPerSec = instantSpeed
                    } else {
                        self.smoothedBytesPerSec = self.smoothedBytesPerSec * 0.75 + instantSpeed * 0.25
                    }
                    self.lastSampleTime = now
                    self.lastSampleBytes = downloaded
                } else if downloaded < self.lastSampleBytes {
                    self.lastSampleTime = now
                    self.lastSampleBytes = downloaded
                    self.smoothedBytesPerSec = 0.0
                }
            } else {
                self.lastSampleTime = now
                self.lastSampleBytes = downloaded
            }

            let ratio = total > 0.0 ? max(0.0, min(1.0, downloaded / total)) : 0.0
            let percent = Int((ratio * 100.0).rounded())
            let downloadedText = self.byteFormatter.string(fromByteCount: Int64(downloaded))
            let totalText = total > 0.0 ? self.byteFormatter.string(fromByteCount: Int64(total)) : "…"

            let etaText: String
            if self.smoothedBytesPerSec > 1024.0 && total > downloaded {
                let remaining = (total - downloaded) / self.smoothedBytesPerSec
                etaText = " • " + self.formatDuration(remaining)
            } else {
                etaText = ""
            }

            let title = count == 1 ? "Téléchargement (\(percent)%)" : "\(count) téléchargements (\(percent)%)"
            let detail = "\(downloadedText) / \(totalText)\(etaText)"
            self.showPill(iconName: "arrow.down.circle.fill", color: .systemOrange, title: title, detail: detail, progress: ratio)
        } else if self.wasDownloading {
            self.wasDownloading = false
            self.lastSampleTime = 0.0
            self.lastSampleBytes = 0.0
            self.smoothedBytesPerSec = 0.0

            let detail = self.isAutoSaveEnabled ? "Enregistré dans « \(self.albumTitle) »" : "Disponible dans Téléchargements"
            self.showTemporaryPill(iconName: "checkmark.circle.fill", color: .systemGreen, title: "Terminé ✓", detail: detail)
            self.processPendingItems()
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        let totalSeconds = max(1, Int(seconds.rounded()))
        if totalSeconds < 60 {
            return "~\(totalSeconds)s"
        }
        let minutes = totalSeconds / 60
        let secs = totalSeconds % 60
        if minutes < 60 {
            return "~\(minutes)m \(secs)s"
        }
        let hours = minutes / 60
        let remMin = minutes % 60
        return "~\(hours)h \(remMin)m"
    }

    private func keyWindow() -> UIWindow? {
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                if let key = windowScene.windows.first(where: { $0.isKeyWindow }) {
                    return key
                }
            }
        }
        return nil
    }

    private func ensurePillView() -> AyuDynamicIslandPillView? {
        guard let window = self.keyWindow() else {
            return nil
        }
        if let existing = self.pillView {
            if existing.superview !== window {
                existing.removeFromSuperview()
                window.addSubview(existing)
                self.layoutPill(existing, in: window)
            }
            window.bringSubviewToFront(existing)
            return existing
        }

        let pill = AyuDynamicIslandPillView(frame: .zero)
        pill.onTap = self.openDownloadsAction
        pill.alpha = 0.0
        pill.transform = CGAffineTransform(scaleX: 0.75, y: 0.75).translatedBy(x: 0.0, y: -12.0)
        window.addSubview(pill)
        self.layoutPill(pill, in: window)
        self.pillView = pill
        return pill
    }

    private func layoutPill(_ pill: AyuDynamicIslandPillView, in window: UIWindow) {
        let width: CGFloat = min(window.bounds.width - 32.0, 290.0)
        let height: CGFloat = 46.0
        let topOffset: CGFloat = max(window.safeAreaInsets.top - 4.0, 12.0)
        pill.frame = CGRect(
            x: floor((window.bounds.width - width) * 0.5),
            y: topOffset,
            width: width,
            height: height
        )
    }

    private func showPill(iconName: String, color: UIColor, title: String, detail: String, progress: Double?) {
        guard let pill = self.ensurePillView() else {
            return
        }
        pill.configure(iconName: iconName, accentColor: color, title: title, detail: detail, progress: progress)
        if pill.alpha < 0.99 {
            UIView.animate(withDuration: 0.32, delay: 0.0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.4, options: [.beginFromCurrentState, .allowUserInteraction]) {
                pill.alpha = 1.0
                pill.transform = .identity
            }
        }
    }

    private func showTemporaryPill(iconName: String, color: UIColor, title: String, detail: String) {
        self.showPill(iconName: iconName, color: color, title: title, detail: detail, progress: nil)
        self.hidePillTimer?.invalidate()
        self.hidePillTimer = SwiftSignalKit.Timer(timeout: 2.5, repeat: false, completion: { [weak self] in
            self?.hidePill()
        }, queue: .mainQueue())
        self.hidePillTimer?.start()
    }

    private func hidePill() {
        guard let pill = self.pillView else {
            return
        }
        UIView.animate(withDuration: 0.25, delay: 0.0, options: [.beginFromCurrentState]) {
            pill.alpha = 0.0
            pill.transform = CGAffineTransform(scaleX: 0.8, y: 0.8).translatedBy(x: 0.0, y: -10.0)
        }
    }
}