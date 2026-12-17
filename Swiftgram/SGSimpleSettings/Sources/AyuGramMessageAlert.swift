import Foundation
import UserNotifications

public struct AyuGramMessageAlert: Equatable {
    public enum Kind: String, Equatable {
        case deleted
        case edited
        case chatDeleted
    }

    public var kind: Kind
    public var peerId: Int64
    public var messageId: Int32?
    public var chatTitle: String
    public var authorName: String
    public var isGroup: Bool
    public var text: String
    public var updatedText: String
    public var hasMedia: Bool
    public var count: Int

    public init(kind: Kind, peerId: Int64, messageId: Int32?, chatTitle: String, authorName: String, isGroup: Bool, text: String, updatedText: String, hasMedia: Bool, count: Int) {
        self.kind = kind
        self.peerId = peerId
        self.messageId = messageId
        self.chatTitle = chatTitle
        self.authorName = authorName
        self.isGroup = isGroup
        self.text = text
        self.updatedText = updatedText
        self.hasMedia = hasMedia
        self.count = count
    }
}

public extension AyuGramNotificationRules {
    func allows(_ alert: AyuGramMessageAlert) -> Bool {
        if alert.isGroup && !self.alertsInGroups {
            return false
        }
        switch alert.kind {
        case .deleted:
            return self.deletedAlerts
        case .edited:
            return self.editedAlerts
        case .chatDeleted:
            return self.chatDeletedAlerts
        }
    }

    static func fill(_ template: String, _ values: [String]) -> String {
        var result = template
        for (index, value) in values.enumerated() {
            result = result.replacingOccurrences(of: "%\(index + 1)$@", with: value)
        }
        if let first = values.first {
            result = result.replacingOccurrences(of: "%@", with: first)
        }
        return result
    }

    private func quoted(_ text: String, hasMedia: Bool) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if flat.isEmpty {
            return AyuGramNotificationRules.localized("Ayu.NotifyRules.Alert.Media", language: self.language, fallback: "media")
        }
        let limit = 160
        if flat.count > limit {
            return "«" + String(flat.prefix(limit)) + "…»"
        }
        return "«" + flat + "»"
    }

    func alertContent(_ alert: AyuGramMessageAlert, accountId: Int64, lockedText: String?) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        let language = self.language
        content.title = alert.chatTitle
        if alert.isGroup && !alert.authorName.isEmpty && alert.kind != .chatDeleted {
            content.subtitle = alert.authorName
        }
        switch alert.kind {
        case .deleted:
            if alert.count > 1 {
                let template = AyuGramNotificationRules.localized("Ayu.NotifyRules.Alert.DeletedMany", language: language, fallback: "Deleted %1$@ messages. Last one: %2$@")
                content.body = AyuGramNotificationRules.fill(template, ["\(alert.count)", self.quoted(alert.text, hasMedia: alert.hasMedia)])
            } else {
                let template = AyuGramNotificationRules.localized("Ayu.NotifyRules.Alert.Deleted", language: language, fallback: "Deleted a message: %@")
                content.body = AyuGramNotificationRules.fill(template, [self.quoted(alert.text, hasMedia: alert.hasMedia)])
            }
        case .edited:
            let template = AyuGramNotificationRules.localized("Ayu.NotifyRules.Alert.Edited", language: language, fallback: "Edited: %1$@ → %2$@")
            content.body = AyuGramNotificationRules.fill(template, [self.quoted(alert.text, hasMedia: alert.hasMedia), self.quoted(alert.updatedText, hasMedia: alert.hasMedia)])
        case .chatDeleted:
            content.body = AyuGramNotificationRules.localized("Ayu.NotifyRules.Alert.ChatDeleted", language: language, fallback: "The chat was deleted. Its messages are kept in AyuGram.")
        }
        if let lockedText {
            content.subtitle = ""
            content.body = lockedText
        }
        content.threadIdentifier = "ayu-alert-\(accountId)-\(alert.peerId)"
        content.userInfo = ["peerId": "\(alert.peerId)", "accountId": "\(accountId)"]
        if !self.isQuiet() {
            content.sound = .default
        }
        return content
    }

    static func post(_ alerts: [AyuGramMessageAlert], accountId: Int64, lockedText: String?, completion: (() -> Void)? = nil) {
        let rules = AyuGramNotificationRules.current
        let allowed = Array(alerts.filter { rules.allows($0) }.prefix(5))
        guard !allowed.isEmpty else {
            completion?()
            return
        }
        let center = UNUserNotificationCenter.current()
        let group = DispatchGroup()
        for alert in allowed {
            let identifier = "ayu-alert-\(accountId)-\(alert.peerId)-\(alert.kind.rawValue)-\(alert.messageId ?? 0)"
            let request = UNNotificationRequest(identifier: identifier, content: rules.alertContent(alert, accountId: accountId, lockedText: lockedText), trigger: nil)
            group.enter()
            center.add(request) { _ in
                group.leave()
            }
        }
        group.notify(queue: .main) {
            completion?()
        }
    }
}
