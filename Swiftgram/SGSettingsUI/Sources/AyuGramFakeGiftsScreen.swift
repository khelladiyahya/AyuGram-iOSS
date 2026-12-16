import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramCore
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import OverlayStatusController
import PromptUI
import SGSimpleSettings
import SGStrings
import AyuGramProfileExtras
import GiftStoreScreen

private enum AyuFakeGiftsSection: Int32 {
    case toggle, mine, search, results
}

private enum AyuFakeGiftsEntry: ItemListNodeEntry {
    case toggle(id: Int, section: AyuFakeGiftsSection, title: String, value: Bool)
    case input(id: Int, section: AyuFakeGiftsSection, text: String, placeholder: String)
    case action(id: Int, section: AyuFakeGiftsSection, title: String, payload: String)
    case destructive(id: Int, section: AyuFakeGiftsSection, title: String)
    case header(id: Int, section: AyuFakeGiftsSection, text: String)
    case footer(id: Int, section: AyuFakeGiftsSection, text: String)
    case status(id: Int, section: AyuFakeGiftsSection, text: String)
    case mine(id: Int, section: AyuFakeGiftsSection, cells: [AyuGramNftGridCell])
    case collections(id: Int, section: AyuFakeGiftsSection, cells: [AyuGramNftGridCell])

    var section: ItemListSectionId {
        switch self {
        case let .toggle(_, section, _, _), let .input(_, section, _, _), let .action(_, section, _, _), let .destructive(_, section, _), let .header(_, section, _), let .footer(_, section, _), let .status(_, section, _), let .mine(_, section, _), let .collections(_, section, _):
            return section.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case let .toggle(id, _, _, _), let .input(id, _, _, _), let .action(id, _, _, _), let .destructive(id, _, _), let .header(id, _, _), let .footer(id, _, _), let .status(id, _, _), let .mine(id, _, _), let .collections(id, _, _):
            return id
        }
    }

    static func <(lhs: AyuFakeGiftsEntry, rhs: AyuFakeGiftsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuFakeGiftsArguments
        switch self {
        case let .toggle(_, _, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon("gift.fill", color: AyuGramRowColor.purple), title: title, value: value, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(value)
            })
        case let .input(_, _, text, placeholder):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .search, clearType: .always, sectionId: self.section, textUpdated: { value in
                arguments.updateQuery(value)
            }, action: {
                arguments.submit()
            })
        case let .action(_, _, title, payload):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon("arrow.right.circle.fill", color: AyuGramRowColor.blue), title: title, label: "", sectionId: self.section, style: .blocks, action: {
                arguments.openSlug(payload)
            })
        case let .destructive(_, _, title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.removeAll()
            })
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .status(_, _, text):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: text, enabled: false, label: "", sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .mine(_, _, cells):
            return AyuGramNftGridItem(context: arguments.context, presentationData: presentationData, cells: cells, sectionId: self.section, action: { index in
                arguments.openMine(index)
            })
        case let .collections(_, _, cells):
            return AyuGramNftGridItem(context: arguments.context, presentationData: presentationData, cells: cells, sectionId: self.section, action: { index in
                arguments.openCollection(index)
            })
        }
    }
}

private final class AyuFakeGiftsArguments {
    let context: AccountContext
    let toggle: (Bool) -> Void
    let updateQuery: (String) -> Void
    let submit: () -> Void
    let openSlug: (String) -> Void
    let openMine: (Int) -> Void
    let openCollection: (Int) -> Void
    let removeAll: () -> Void

    init(context: AccountContext, toggle: @escaping (Bool) -> Void, updateQuery: @escaping (String) -> Void, submit: @escaping () -> Void, openSlug: @escaping (String) -> Void, openMine: @escaping (Int) -> Void, openCollection: @escaping (Int) -> Void, removeAll: @escaping () -> Void) {
        self.context = context
        self.toggle = toggle
        self.updateQuery = updateQuery
        self.submit = submit
        self.openSlug = openSlug
        self.openMine = openMine
        self.openCollection = openCollection
        self.removeAll = removeAll
    }
}

private final class AyuFakeGiftsHolder {
    let disposables = DisposableSet()

    deinit {
        self.disposables.dispose()
    }
}

private func ayuFakeSearchKey(_ value: String) -> String {
    return String(String.UnicodeScalarView(value.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }))
}

private func ayuFakeCollectible(_ gift: StarGift.Gift) -> Bool {
    guard let title = gift.title, !title.isEmpty else {
        return false
    }
    return gift.upgradeVariantsCount != nil || (gift.availability?.resale ?? 0) > 0
}

private func ayuFakeSlugBase(sample: StarGift.UniqueGift?, title: String) -> String {
    if let sample, let base = sample.slug.split(separator: "-").first, !base.isEmpty {
        return String(base)
    }
    return String(String.UnicodeScalarView(title.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }))
}

private func ayuFakeQuery(_ query: String) -> (name: String, number: Int?) {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let hashIndex = trimmed.lastIndex(of: "#") else {
        return (trimmed, nil)
    }
    let name = String(trimmed[..<hashIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
    let digits = String(trimmed[trimmed.index(after: hashIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let value = Int(digits), value > 0, value < 10_000_000 else {
        return (name, nil)
    }
    return (name, value)
}

private func ayuFakeFetch(context: AccountContext, slug: String, present: @escaping (ViewController) -> Void, completion: @escaping (StarGift.UniqueGift) -> Void) -> Disposable {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let locale = data.strings.baseLanguageCode
    let progress = OverlayStatusController(theme: data.theme, type: .loading(cancelled: nil))
    present(progress)
    return (AyuGramFakeNftResolver.shared.fetch(engine: context.engine, slug: slug)
    |> deliverOnMainQueue).start(next: { gift in
        progress.dismiss()
        completion(gift)
    }, error: { error in
        progress.dismiss()
        let text: String
        switch error {
        case .alreadyBurned:
            text = i18n("Ayu.ProfileExtras.Error.NftBurned", locale)
        case .invalidSlug:
            text = i18n("Ayu.ProfileExtras.Error.NftNotFound", locale)
        case .generic:
            text = i18n("Ayu.ProfileExtras.Error.Network", locale)
        }
        present(textAlertController(context: context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: data.strings.Common_OK, action: {})]))
    })
}

private func ayuFakeAdd(context: AccountContext, gift: StarGift.UniqueGift, present: (ViewController) -> Void) {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let locale = data.strings.baseLanguageCode
    let store = AyuGramLocalFakeGifts.shared
    let accountPeerId = context.account.peerId
    if store.contains(slug: gift.slug, accountPeerId: accountPeerId) || store.add(gift, accountPeerId: accountPeerId) {
        HapticFeedback().success()
        present(OverlayStatusController(theme: data.theme, type: .genericSuccess(i18n("Ayu.NftSearch.AddedToast", locale, "\(gift.title) #\(gift.number)"), false)))
    } else {
        present(textAlertController(context: context, title: nil, text: i18n("Ayu.FakeGifts.Limit", locale, "\(AyuGramLocalFakeGifts.limit)"), actions: [TextAlertAction(type: .defaultAction, title: data.strings.Common_OK, action: {})]))
    }
}

private func ayuFakePicker(context: AccountContext, gift: StarGift.Gift, holder: AyuFakeGiftsHolder) -> GiftStoreFakePicker {
    let locale = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    let store = AyuGramLocalFakeGifts.shared
    let accountPeerId = context.account.peerId
    return GiftStoreFakePicker(
        addTitle: i18n("Ayu.NftSearch.Add", locale),
        addedTitle: i18n("Ayu.NftSearch.Added", locale),
        numberTitle: i18n("Ayu.FakeGifts.Number", locale),
        subtitle: i18n("Ayu.FakeGifts.CatalogSubtitle", locale),
        isAdded: { uniqueGift in
            return store.contains(slug: uniqueGift.slug, accountPeerId: accountPeerId)
        },
        toggle: { uniqueGift in
            if store.contains(slug: uniqueGift.slug, accountPeerId: accountPeerId) {
                store.remove(slug: uniqueGift.slug, accountPeerId: accountPeerId)
                return true
            }
            return store.add(uniqueGift, accountPeerId: accountPeerId)
        },
        findNumber: { sample, controller in
            guard let parent = controller() else {
                return
            }
            let base = ayuFakeSlugBase(sample: sample, title: gift.title ?? "")
            let prompt = promptController(context: context, text: i18n("Ayu.FakeGifts.NumberTitle", locale, gift.title ?? ""), value: nil, placeholder: i18n("Ayu.NftSearch.NumberPlaceholder", locale), characterLimit: 9, apply: { [weak parent] value in
                guard let value else {
                    return
                }
                let digits = value.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespacesAndNewlines))
                guard let number = Int(digits), number > 0, number < 10_000_000 else {
                    return
                }
                let slug = base + "-" + String(number)
                guard AyuGramProfileNft.isValidSlug(slug) else {
                    return
                }
                holder.disposables.add(ayuFakeFetch(context: context, slug: slug, present: { next in
                    parent?.present(next, in: .window(.root))
                }, completion: { uniqueGift in
                    ayuFakeAdd(context: context, gift: uniqueGift, present: { next in
                        parent?.present(next, in: .window(.root))
                    })
                }))
            })
            parent.present(prompt, in: .window(.root))
        },
        updated: store.revisions()
    )
}

public func ayuGramFakeGiftsController(context: AccountContext) -> ViewController {
    let holder = AyuFakeGiftsHolder()
    let store = AyuGramLocalFakeGifts.shared
    let accountPeerId = context.account.peerId
    var query = ""
    var catalog: [StarGift.Gift]?
    var shown: [StarGift.Gift] = []
    var mine: [StarGift.UniqueGift] = []
    let updates = ValuePromise<Int>(0, ignoreRepeated: false)
    var revision = 0
    let changed: () -> Void = {
        revision += 1
        updates.set(revision)
    }
    var presentImpl: ((ViewController) -> Void)?
    var pushImpl: ((ViewController) -> Void)?

    holder.disposables.add(store.revisions().start(next: { _ in
        changed()
    }))
    holder.disposables.add(context.engine.payments.keepStarGiftsUpdated().start())
    holder.disposables.add((context.engine.payments.cachedStarGifts()
    |> deliverOnMainQueue).start(next: { gifts in
        guard let gifts else {
            return
        }
        var seen = Set<String>()
        var result: [StarGift.Gift] = []
        for gift in gifts {
            guard case let .generic(value) = gift, ayuFakeCollectible(value), let title = value.title else {
                continue
            }
            let key = ayuFakeSearchKey(title)
            if seen.contains(key) {
                continue
            }
            seen.insert(key)
            result.append(value)
        }
        catalog = result
        changed()
    }))

    func openSlug(_ slug: String) {
        holder.disposables.add(ayuFakeFetch(context: context, slug: slug, present: { controller in
            presentImpl?(controller)
        }, completion: { gift in
            ayuFakeAdd(context: context, gift: gift, present: { controller in
                presentImpl?(controller)
            })
        }))
    }

    func filteredCatalog() -> [StarGift.Gift] {
        guard let catalog else {
            return []
        }
        if AyuGramProfileNft.parseSlug(query) != nil, ayuFakeQuery(query).number == nil {
            return catalog
        }
        let key = ayuFakeSearchKey(ayuFakeQuery(query).name)
        if key.isEmpty {
            return catalog
        }
        return catalog.filter { ayuFakeSearchKey($0.title ?? "").contains(key) }
    }

    func numberSlug() -> String? {
        let parsed = ayuFakeQuery(query)
        guard let number = parsed.number, !parsed.name.isEmpty, let gift = filteredCatalog().first else {
            return nil
        }
        let slug = ayuFakeSlugBase(sample: nil, title: gift.title ?? "") + "-" + String(number)
        return AyuGramProfileNft.isValidSlug(slug) ? slug : nil
    }

    let arguments = AyuFakeGiftsArguments(context: context, toggle: { value in
        store.isEnabled = value
    }, updateQuery: { value in
        query = value
        changed()
    }, submit: {
        if let slug = numberSlug() {
            openSlug(slug)
        } else if let slug = AyuGramProfileNft.parseSlug(query) {
            openSlug(slug)
        }
    }, openSlug: { slug in
        openSlug(slug)
    }, openMine: { index in
        guard index >= 0, index < mine.count else {
            return
        }
        let gift = mine[index]
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        presentImpl?(textAlertController(context: context, title: nil, text: i18n("Ayu.FakeGifts.RemoveOne", locale, "\(gift.title) #\(gift.number)"), actions: [
            TextAlertAction(type: .genericAction, title: data.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .destructiveAction, title: i18n("Ayu.FakeGifts.Remove", locale), action: {
                store.remove(slug: gift.slug, accountPeerId: accountPeerId)
                HapticFeedback().tap()
            })
        ]))
    }, openCollection: { index in
        guard index >= 0, index < shown.count else {
            return
        }
        let gift = shown[index]
        pushImpl?(GiftStoreScreen(context: context, peerId: accountPeerId, gift: gift, fakePicker: ayuFakePicker(context: context, gift: gift, holder: holder)))
    }, removeAll: {
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        presentImpl?(textAlertController(context: context, title: nil, text: i18n("Ayu.FakeGifts.RemoveAllConfirm", locale), actions: [
            TextAlertAction(type: .genericAction, title: data.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .destructiveAction, title: i18n("Ayu.FakeGifts.RemoveAll", locale), action: {
                store.removeAll(accountPeerId: accountPeerId)
            })
        ]))
    })

    let signal = combineLatest(context.sharedContext.presentationData, updates.get())
    |> deliverOnMainQueue
    |> map { data, _ -> (ItemListControllerState, (ItemListNodeState, AyuFakeGiftsArguments)) in
        let locale = data.strings.baseLanguageCode
        var entries: [AyuFakeGiftsEntry] = []
        entries.append(.toggle(id: 0, section: .toggle, title: i18n("Ayu.FakeGifts.Toggle", locale), value: store.isEnabled))
        entries.append(.footer(id: 1, section: .toggle, text: i18n("Ayu.FakeGifts.Info", locale)))

        mine = store.gifts(accountPeerId: accountPeerId)
        if !mine.isEmpty {
            entries.append(.header(id: 10, section: .mine, text: i18n("Ayu.FakeGifts.Mine", locale, "\(mine.count)")))
            let cells = mine.map { gift -> AyuGramNftGridCell in
                return AyuGramNftGridCell(id: "m" + gift.slug, content: .unique(gift, button: i18n("Ayu.FakeGifts.Remove", locale)), isChecked: true)
            }
            entries.append(.mine(id: 11, section: .mine, cells: cells))
            entries.append(.destructive(id: 12, section: .mine, title: i18n("Ayu.FakeGifts.RemoveAll", locale)))
        }

        entries.append(.input(id: 20, section: .search, text: query, placeholder: i18n("Ayu.FakeGifts.Placeholder", locale)))
        if let slug = numberSlug() {
            entries.append(.action(id: 21, section: .search, title: i18n("Ayu.NftSearch.OpenSlug", locale, slug), payload: slug))
        } else if let slug = AyuGramProfileNft.parseSlug(query) {
            entries.append(.action(id: 21, section: .search, title: i18n("Ayu.NftSearch.OpenSlug", locale, slug), payload: slug))
        }
        entries.append(.footer(id: 22, section: .search, text: i18n("Ayu.FakeGifts.SearchInfo", locale)))

        entries.append(.header(id: 30, section: .results, text: i18n("Ayu.NftSearch.Collections", locale)))
        if catalog != nil {
            shown = Array(filteredCatalog().prefix(80))
            if shown.isEmpty {
                entries.append(.status(id: 31, section: .results, text: i18n("Ayu.NftSearch.Empty", locale)))
            } else {
                let cells = shown.map { gift -> AyuGramNftGridCell in
                    let total = Int64(gift.availability?.total ?? 0)
                    let count = total > 0 ? total : (gift.availability?.resale ?? 0)
                    let label = count > 0 ? i18n("Ayu.NftSearch.Found", locale, presentationStringsFormattedNumber(count, data.dateTimeFormat.groupingSeparator)) : (gift.title ?? "")
                    return AyuGramNftGridCell(id: "c\(gift.id)", content: .collection(gift, count: label))
                }
                entries.append(.collections(id: 32, section: .results, cells: cells))
            }
        } else {
            shown = []
            entries.append(.status(id: 31, section: .results, text: i18n("Ayu.ProfileExtras.Loading", locale)))
        }

        let state = ItemListControllerState(presentationData: ItemListPresentationData(data), title: .text(i18n("Ayu.FakeGifts.Title", locale)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: data.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(data), entries: entries, style: .blocks, animateChanges: false)
        return (state, (listState, arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    controller.didDisappear = { _ in
        let _ = holder
    }
    presentImpl = { [weak controller] next in
        controller?.present(next, in: .window(.root))
    }
    pushImpl = { [weak controller] next in
        (controller?.navigationController as? NavigationController)?.pushViewController(next)
    }
    return controller
}
