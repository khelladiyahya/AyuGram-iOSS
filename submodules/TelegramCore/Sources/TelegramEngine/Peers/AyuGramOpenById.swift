import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi

public enum AyuOpenByIdResult {
    case full(EnginePeer)
    case partial(EnginePeer)
    case notFound
}

private enum AyuOpenByIdState {
    case none
    case partial(EnginePeer)
    case full(EnginePeer)

    var isFull: Bool {
        if case .full = self {
            return true
        }
        return false
    }

    var result: AyuOpenByIdResult {
        switch self {
        case .none:
            return .notFound
        case let .partial(peer):
            return .partial(peer)
        case let .full(peer):
            return .full(peer)
        }
    }
}

private let ayuOpenByIdUsernamePatterns: [String] = [
    "(?:^|[^A-Za-z0-9_])@([A-Za-z][A-Za-z0-9_]{3,31})",
    "(?:t\\.me|telegram\\.me|telegram\\.dog)/([A-Za-z][A-Za-z0-9_]{3,31})"
]

private func ayuOpenByIdAfter(_ signal: Signal<Void, NoError>) -> Signal<Void, NoError> {
    return signal |> reduceLeft(value: Void(), f: { _, _ in
        return Void()
    })
}

private func ayuOpenByIdState(account: Account, peerId: PeerId) -> Signal<AyuOpenByIdState, NoError> {
    return account.postbox.transaction { transaction -> AyuOpenByIdState in
        guard let user = transaction.getPeer(peerId) as? TelegramUser, let accessHash = user.accessHash else {
            return .none
        }
        if case .personal = accessHash {
            return .full(EnginePeer(user))
        }
        return .partial(EnginePeer(user))
    }
}

private func ayuOpenByIdStore(account: Account, users: [Api.User]) -> Signal<Void, NoError> {
    if users.isEmpty {
        return .single(Void())
    }
    return account.postbox.transaction { transaction -> Void in
        updatePeers(transaction: transaction, accountPeerId: account.peerId, peers: AccumulatedPeers(users: users))
    }
}

private func ayuOpenByIdDirect(account: Account, peerId: PeerId) -> Signal<Void, NoError> {
    return account.postbox.transaction { transaction -> Int64 in
        if let user = transaction.getPeer(peerId) as? TelegramUser, let accessHash = user.accessHash, case let .personal(value) = accessHash {
            return value
        }
        return 0
    }
    |> mapToSignal { accessHash -> Signal<Void, NoError> in
        return account.network.request(Api.functions.users.getUsers(id: [.inputUser(.init(userId: peerId.id._internalGetInt64Value(), accessHash: accessHash))]))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<[Api.User]?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { users -> Signal<Void, NoError> in
            return ayuOpenByIdStore(account: account, users: (users ?? []).filter { $0.peerId == peerId })
        }
    }
}

private func ayuOpenByIdUsernames(in text: String, into result: inout [String]) {
    let range = NSRange(text.startIndex..., in: text)
    for pattern in ayuOpenByIdUsernamePatterns.compactMap({ try? NSRegularExpression(pattern: $0) }) {
        for match in pattern.matches(in: text, range: range) {
            guard match.numberOfRanges > 1, let found = Range(match.range(at: 1), in: text) else {
                continue
            }
            let name = String(text[found])
            if !result.contains(where: { $0.lowercased() == name.lowercased() }) {
                result.append(name)
            }
        }
    }
}

private func ayuOpenByIdCandidates(results: [Api.BotInlineResult], queryId: Int64, users: [Api.User], peerId: PeerId, bot: String) -> [String] {
    var names: [String] = []
    for apiUser in users where apiUser.peerId == peerId {
        let user = TelegramUser(user: apiUser)
        for name in user.usernames.map({ $0.username }) + [user.username].compactMap({ $0 }) where !name.isEmpty {
            if !names.contains(where: { $0.lowercased() == name.lowercased() }) {
                names.append(name)
            }
        }
    }
    var texts: [String] = []
    for apiResult in results {
        let result = ChatContextResult(apiResult: apiResult, queryId: queryId)
        texts.append(result.title ?? "")
        texts.append(result.description ?? "")
        var entities: TextEntitiesMessageAttribute?
        switch result.message {
        case let .auto(caption, captionEntities, _):
            texts.append(caption)
            entities = captionEntities
        case let .text(text, textEntities, _, _, _, _):
            texts.append(text)
            entities = textEntities
        case let .webpage(text, textEntities, url, _, _):
            texts.append(text)
            texts.append(url)
            entities = textEntities
        default:
            break
        }
        for entity in entities?.entities ?? [] {
            if case let .TextUrl(url) = entity.type {
                texts.append(url)
            }
        }
    }
    for text in texts where !text.isEmpty {
        ayuOpenByIdUsernames(in: text, into: &names)
    }
    let botName = bot.lowercased()
    return Array(names.filter { $0.lowercased() != botName }.prefix(6))
}

private func ayuOpenByIdInline(account: Account, peerId: PeerId, bot: String) -> Signal<[String], NoError> {
    return _internal_resolvePeerByName(account: account, name: bot, referrer: nil)
    |> filter { result -> Bool in
        if case .result = result {
            return true
        }
        return false
    }
    |> take(1)
    |> mapToSignal { result -> Signal<Api.InputUser?, NoError> in
        guard case let .result(botId) = result, let botId else {
            return .single(nil)
        }
        return account.postbox.transaction { transaction -> Api.InputUser? in
            guard let peer = transaction.getPeer(botId) as? TelegramUser, peer.botInfo != nil else {
                return nil
            }
            return apiInputUser(peer)
        }
    }
    |> mapToSignal { inputBot -> Signal<[String], NoError> in
        guard let inputBot else {
            return .single([])
        }
        return account.network.request(Api.functions.messages.getInlineBotResults(flags: 0, bot: inputBot, peer: .inputPeerSelf, geoPoint: nil, query: "\(peerId.id._internalGetInt64Value())", offset: ""))
        |> map(Optional.init)
        |> `catch` { _ -> Signal<Api.messages.BotResults?, NoError> in
            return .single(nil)
        }
        |> mapToSignal { response -> Signal<[String], NoError> in
            guard let response else {
                return .single([])
            }
            switch response {
            case let .botResults(data):
                let names = ayuOpenByIdCandidates(results: data.results, queryId: data.queryId, users: data.users, peerId: peerId, bot: bot)
                return ayuOpenByIdAfter(ayuOpenByIdStore(account: account, users: data.users))
                |> map { _ -> [String] in
                    return names
                }
            }
        }
    }
}

private func ayuOpenByIdResolve(account: Account, peerId: PeerId, names: [String]) -> Signal<AyuOpenByIdState, NoError> {
    guard let name = names.first else {
        return ayuOpenByIdState(account: account, peerId: peerId)
    }
    let rest = Array(names.dropFirst())
    return _internal_resolvePeerByName(account: account, name: name, referrer: nil)
    |> filter { result -> Bool in
        if case .result = result {
            return true
        }
        return false
    }
    |> take(1)
    |> mapToSignal { _ -> Signal<AyuOpenByIdState, NoError> in
        return ayuOpenByIdState(account: account, peerId: peerId)
    }
    |> mapToSignal { state -> Signal<AyuOpenByIdState, NoError> in
        if state.isFull {
            return .single(state)
        }
        return ayuOpenByIdResolve(account: account, peerId: peerId, names: rest)
    }
}

private func ayuOpenByIdBots(account: Account, peerId: PeerId, bots: [String]) -> Signal<AyuOpenByIdState, NoError> {
    guard let bot = bots.first else {
        return ayuOpenByIdState(account: account, peerId: peerId)
    }
    let rest = Array(bots.dropFirst())
    return ayuOpenByIdInline(account: account, peerId: peerId, bot: bot)
    |> mapToSignal { names -> Signal<AyuOpenByIdState, NoError> in
        return ayuOpenByIdState(account: account, peerId: peerId)
        |> mapToSignal { state -> Signal<AyuOpenByIdState, NoError> in
            if state.isFull {
                return .single(state)
            }
            return ayuOpenByIdResolve(account: account, peerId: peerId, names: names)
        }
    }
    |> mapToSignal { state -> Signal<AyuOpenByIdState, NoError> in
        if state.isFull {
            return .single(state)
        }
        return ayuOpenByIdBots(account: account, peerId: peerId, bots: rest)
    }
}

func _internal_ayuOpenById(account: Account, userId: Int64, bots: [String]) -> Signal<AyuOpenByIdResult, NoError> {
    guard userId > 0 else {
        return .single(.notFound)
    }
    let peerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(userId))
    return ayuOpenByIdState(account: account, peerId: peerId)
    |> mapToSignal { state -> Signal<AyuOpenByIdState, NoError> in
        if state.isFull {
            return .single(state)
        }
        return ayuOpenByIdAfter(ayuOpenByIdDirect(account: account, peerId: peerId))
        |> mapToSignal { _ -> Signal<AyuOpenByIdState, NoError> in
            return ayuOpenByIdState(account: account, peerId: peerId)
        }
    }
    |> mapToSignal { state -> Signal<AyuOpenByIdState, NoError> in
        if state.isFull {
            return .single(state)
        }
        return ayuOpenByIdBots(account: account, peerId: peerId, bots: bots)
    }
    |> map { state -> AyuOpenByIdResult in
        return state.result
    }
}
