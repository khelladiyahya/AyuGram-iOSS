import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import PromptUI
import OverlayStatusController
import SGStrings

public enum AyuGramOpenById {
    static let fallbackBots = ["usinfobot"]
    private static let relayBotKey = "ayuGram.openById.relayBot"
    private static let botName = try? NSRegularExpression(pattern: "^[A-Za-z][A-Za-z0-9_]{3,31}$")

    public static func parse(_ input: String) -> Int64? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["tg://user?id=", "tg://openmessage?user_id=", "id:", "id", "ID:", "ID"] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        guard !text.isEmpty, text.count <= 19, text.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int64(text), value > 0 else {
            return nil
        }
        return value
    }

    private static func valid(_ name: String) -> Bool {
        let range = NSRange(name.startIndex..., in: name)
        return botName?.firstMatch(in: name, range: range) != nil
    }

    static func relayBot() -> Signal<String?, NoError> {
        let cached = UserDefaults.standard.string(forKey: relayBotKey).flatMap { valid($0) ? $0 : nil }
        let fetch = Signal<String?, NoError> { subscriber in
            guard let url = URL(string: AyuGramPushRelay.baseURL + "/lookup/bot") else {
                subscriber.putNext(nil)
                subscriber.putCompletion()
                return EmptyDisposable
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 6.0
            let task = URLSession.shared.dataTask(with: request, completionHandler: { data, response, _ in
                var name: String?
                if (response as? HTTPURLResponse)?.statusCode == 200, let data, let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let value = json["username"] as? String, AyuGramOpenById.valid(value) {
                    name = value
                    UserDefaults.standard.set(value, forKey: AyuGramOpenById.relayBotKey)
                }
                subscriber.putNext(name)
                subscriber.putCompletion()
            })
            task.resume()
            return ActionDisposable {
                task.cancel()
            }
        }
        if let cached {
            let _ = fetch.startStandalone()
            return .single(cached)
        }
        return fetch
    }

    static func bots() -> Signal<[String], NoError> {
        return relayBot()
        |> map { relay -> [String] in
            var result: [String] = []
            if let relay {
                result.append(relay)
            }
            for bot in fallbackBots where !result.contains(where: { $0.lowercased() == bot }) {
                result.append(bot)
            }
            return result
        }
    }
}

public func ayuGramOpenProfileById(context: AccountContext, id: Int64, push: @escaping (ViewController) -> Void, present: @escaping (ViewController) -> Void) {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let locale = data.strings.baseLanguageCode
    let disposable = MetaDisposable()
    let progress = OverlayStatusController(theme: data.theme, type: .loading(cancelled: {
        disposable.dispose()
    }))
    present(progress)
    disposable.set((AyuGramOpenById.bots()
    |> mapToSignal { bots -> Signal<AyuOpenByIdResult, NoError> in
        return context.engine.peers.ayuOpenById(id: id, bots: bots)
    }
    |> timeout(40.0, queue: Queue.mainQueue(), alternate: .single(.notFound))
    |> deliverOnMainQueue).startStrict(next: { result in
        progress.dismiss()
        let peer: EnginePeer
        switch result {
        case let .full(value), let .partial(value):
            peer = value
        case .notFound:
            present(textAlertController(context: context, title: i18n("Ayu.OpenById.Title", locale), text: i18n("Ayu.OpenById.NotFound", locale, "\(id)"), actions: [
                TextAlertAction(type: .defaultAction, title: data.strings.Common_OK, action: {})
            ]))
            return
        }
        Task { @MainActor in
            context.sharedContext.pushPeerInfoController(context: context, peer: peer, push: { controller in
                push(controller)
            })
        }
    }))
}

public func ayuGramOpenByIdPrompt(context: AccountContext, push: @escaping (ViewController) -> Void, present: @escaping (ViewController) -> Void) {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let locale = data.strings.baseLanguageCode
    present(promptController(context: context, text: i18n("Ayu.OpenById.Prompt", locale), value: "", placeholder: "123456789", characterLimit: 40, apply: { value in
        guard let value else {
            return
        }
        guard let id = AyuGramOpenById.parse(value) else {
            present(textAlertController(context: context, title: nil, text: i18n("Ayu.OpenById.Invalid", locale), actions: [
                TextAlertAction(type: .defaultAction, title: data.strings.Common_OK, action: {})
            ]))
            return
        }
        ayuGramOpenProfileById(context: context, id: id, push: push, present: present)
    }))
}
