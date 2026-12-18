import Foundation
import Postbox
import TelegramCore
import SwiftSignalKit
import AccountContext
import SGSimpleSettings

func ayuGramApplyLocalEdit(context: AccountContext, messageId: MessageId, text: String, entities: TextEntitiesMessageAttribute?) {
    AyuGramLocalEdits.shared.mark(account: context.account.peerId.toInt64(), peer: messageId.peerId.toInt64(), namespace: messageId.namespace, id: messageId.id, text: text)
    let _ = context.account.postbox.transaction { transaction -> Void in
        transaction.updateMessage(messageId, update: { currentMessage in
            var attributes = currentMessage.attributes.filter { !($0 is TextEntitiesMessageAttribute) && !($0 is RichTextMessageAttribute) }
            if let entities {
                attributes.append(entities)
            }
            let storeForwardInfo = currentMessage.forwardInfo.flatMap(StoreMessageForwardInfo.init)
            return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: text, attributes: attributes, media: currentMessage.media))
        })
    }.startStandalone()
}
