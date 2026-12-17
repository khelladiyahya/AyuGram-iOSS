import Foundation
import Postbox
import SwiftSignalKit
import SGSimpleSettings

private let ayuGramMessageAlertPipe = ValuePipe<(String, [AyuGramMessageAlert])>()

public func ayuGramMessageAlerts(postbox: Postbox) -> Signal<[AyuGramMessageAlert], NoError> {
    let basePath = postbox.mediaBox.basePath
    return ayuGramMessageAlertPipe.signal()
    |> filter { $0.0 == basePath }
    |> map { $0.1 }
}

func ayuGramEmitMessageAlerts(mediaBox: MediaBox, alerts: [AyuGramMessageAlert]) {
    guard !alerts.isEmpty else { return }
    ayuGramMessageAlertPipe.putNext((mediaBox.basePath, alerts))
}

private func ayuGramAlertChat(transaction: Transaction, peerId: PeerId, rules: AyuGramNotificationRules) -> (title: String, isGroup: Bool)? {
    guard let peer = transaction.getPeer(peerId) else { return nil }
    let isGroup: Bool
    if let user = peer as? TelegramUser {
        if user.botInfo != nil || peerId.id._internalGetInt64Value() == 777000 {
            return nil
        }
        isGroup = false
    } else if peer is TelegramGroup {
        isGroup = true
    } else if let channel = peer as? TelegramChannel, case .group = channel.info {
        isGroup = true
    } else {
        return nil
    }
    if isGroup && !rules.alertsInGroups {
        return nil
    }
    if let settings = transaction.getPeerNotificationSettings(id: peerId) as? TelegramPeerNotificationSettings, case let .muted(until) = settings.muteState, until > Int32(Date().timeIntervalSince1970) {
        return nil
    }
    return (String(peer.debugDisplayTitle.prefix(128)), isGroup)
}

private func ayuGramAlertable(_ message: Message) -> Bool {
    guard message.flags.contains(.Incoming), message.ayuHistory?.deletedAt == nil else { return false }
    if message.media.contains(where: { $0 is TelegramMediaAction }) {
        return false
    }
    if let author = message.author as? TelegramUser, author.botInfo != nil {
        return false
    }
    return true
}

private func ayuGramAuthorName(_ message: Message, fallback: String) -> String {
    return String((message.author?.debugDisplayTitle ?? fallback).prefix(128))
}

func ayuGramDeletionAlerts(transaction: Transaction, ids: [MessageId]) -> [AyuGramMessageAlert] {
    let rules = AyuGramNotificationRules.current
    guard rules.deletedAlerts || rules.chatDeletedAlerts else { return [] }
    var result: [AyuGramMessageAlert] = []
    for (peerId, peerIds) in Dictionary(grouping: ids, by: { $0.peerId }) {
        guard peerId.namespace != Namespaces.Peer.SecretChat, let chat = ayuGramAlertChat(transaction: transaction, peerId: peerId, rules: rules) else { continue }
        let messages = peerIds.compactMap { transaction.getMessage($0) }.filter(ayuGramAlertable)
        guard let last = messages.max(by: { $0.index < $1.index }) else { continue }
        result.append(AyuGramMessageAlert(kind: .deleted, peerId: peerId.toInt64(), messageId: last.id.id, chatTitle: chat.title, authorName: ayuGramAuthorName(last, fallback: chat.title), isGroup: chat.isGroup, text: String(ayuGramContentText(text: last.text, attributes: last.attributes).prefix(512)), updatedText: "", hasMedia: !last.media.isEmpty, count: messages.count))
    }
    return result
}

func ayuGramFinishDeletionAlerts(_ alerts: [AyuGramMessageAlert], deletedChats: [PeerId]) -> [AyuGramMessageAlert] {
    let rules = AyuGramNotificationRules.current
    let chats = Set(deletedChats.map { $0.toInt64() })
    var result: [AyuGramMessageAlert] = []
    for alert in alerts {
        if chats.contains(alert.peerId) {
            if rules.chatDeletedAlerts {
                var chat = alert
                chat.kind = .chatDeleted
                chat.messageId = nil
                result.append(chat)
            }
        } else if rules.deletedAlerts {
            result.append(alert)
        }
    }
    return result
}

func ayuGramEditAlert(transaction: Transaction, previous: Message, updated: StoreMessage) -> AyuGramMessageAlert? {
    let rules = AyuGramNotificationRules.current
    guard rules.editedAlerts, previous.id.namespace == Namespaces.Message.Cloud, previous.id.peerId.namespace != Namespaces.Peer.SecretChat, ayuGramAlertable(previous) else { return nil }
    let before = ayuGramContentText(text: previous.text, attributes: previous.attributes)
    let after = ayuGramContentText(text: updated.text, attributes: updated.attributes)
    guard before != after, let chat = ayuGramAlertChat(transaction: transaction, peerId: previous.id.peerId, rules: rules) else { return nil }
    return AyuGramMessageAlert(kind: .edited, peerId: previous.id.peerId.toInt64(), messageId: previous.id.id, chatTitle: chat.title, authorName: ayuGramAuthorName(previous, fallback: chat.title), isGroup: chat.isGroup, text: String(before.prefix(512)), updatedText: String(after.prefix(512)), hasMedia: !previous.media.isEmpty, count: 1)
}

public extension TelegramEngine.Messages {
    func ayuGramMessageAlerts() -> Signal<[AyuGramMessageAlert], NoError> {
        return TelegramCore.ayuGramMessageAlerts(postbox: self.account.postbox)
    }
}
