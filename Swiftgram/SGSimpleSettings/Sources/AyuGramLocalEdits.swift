import Foundation

public final class AyuGramLocalEdits {
    public static let shared = AyuGramLocalEdits()

    public static let didChange = Notification.Name("AyuGram.LocalEdits.didChange")

    private static let entriesKey = "ayugram.localEdits.entries.v1"
    private static let orderKey = "ayugram.localEdits.order.v1"
    private static let limit = 500

    private let lock = NSLock()
    private var entries: [String: String]
    private var order: [String]
    private var session: String?

    private init() {
        self.entries = (UserDefaults.standard.dictionary(forKey: AyuGramLocalEdits.entriesKey) as? [String: String]) ?? [:]
        self.order = (UserDefaults.standard.array(forKey: AyuGramLocalEdits.orderKey) as? [String]) ?? []
    }

    public static var isEnabled: Bool {
        return AyuGramSettings.shared.extra.localEdit
    }

    private static func key(account: Int64, peer: Int64, namespace: Int32, id: Int32) -> String {
        return "\(account)_\(peer)_\(namespace)_\(id)"
    }

    public func beginSession(account: Int64, peer: Int64, namespace: Int32, id: Int32) {
        self.lock.lock()
        self.session = AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
        self.lock.unlock()
    }

    public func cancelSession() {
        self.lock.lock()
        self.session = nil
        self.lock.unlock()
    }

    public func hasSession(account: Int64, peer: Int64, namespace: Int32, id: Int32) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.session == AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
    }

    public func consumeSession(account: Int64, peer: Int64, namespace: Int32, id: Int32) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        let matches = self.session == AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
        self.session = nil
        return matches
    }

    public func mark(account: Int64, peer: Int64, namespace: Int32, id: Int32, text: String) {
        let key = AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
        self.lock.lock()
        self.entries[key] = text
        self.order.removeAll(where: { $0 == key })
        self.order.append(key)
        while self.order.count > AyuGramLocalEdits.limit {
            let removed = self.order.removeFirst()
            self.entries.removeValue(forKey: removed)
        }
        self.persistLocked()
        self.lock.unlock()
        NotificationCenter.default.post(name: AyuGramLocalEdits.didChange, object: nil)
    }

    public func clear(account: Int64, peer: Int64, namespace: Int32, id: Int32) {
        let key = AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
        self.lock.lock()
        let removed = self.entries.removeValue(forKey: key) != nil
        if removed {
            self.order.removeAll(where: { $0 == key })
            self.persistLocked()
        }
        self.lock.unlock()
        if removed {
            NotificationCenter.default.post(name: AyuGramLocalEdits.didChange, object: nil)
        }
    }

    public func isEditedLocally(account: Int64, peer: Int64, namespace: Int32, id: Int32, text: String) -> Bool {
        let key = AyuGramLocalEdits.key(account: account, peer: peer, namespace: namespace, id: id)
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let stored = self.entries[key] else {
            return false
        }
        return stored == text
    }

    private func persistLocked() {
        UserDefaults.standard.set(self.entries, forKey: AyuGramLocalEdits.entriesKey)
        UserDefaults.standard.set(self.order, forKey: AyuGramLocalEdits.orderKey)
    }
}
