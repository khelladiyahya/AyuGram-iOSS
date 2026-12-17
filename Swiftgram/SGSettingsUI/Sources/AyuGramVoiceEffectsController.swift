import Foundation
import UIKit
import Speech
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import PromptUI
import UndoUI
import SGSimpleSettings
import SGStrings

private enum AyuVoiceEffectsSection: Int32 {
    case voice
    case equalizer
    case bleep
    case preview
}

private enum AyuVoiceEffectsToggle {
    case robot
    case equalizer
    case bleep
    case preview
}

private enum AyuVoiceEffectsBand: Int {
    case bass
    case mid
    case treble

    var titleKey: String {
        switch self {
        case .bass:
            return "Ayu.VoiceFx.Bass"
        case .mid:
            return "Ayu.VoiceFx.Mid"
        case .treble:
            return "Ayu.VoiceFx.Treble"
        }
    }

    func value(_ settings: AyuGramVoiceEffectsSettings) -> Int32 {
        switch self {
        case .bass:
            return settings.bass
        case .mid:
            return settings.mid
        case .treble:
            return settings.treble
        }
    }
}

private final class AyuVoiceEffectsArguments {
    let selectPreset: (AyuGramVoicePreset) -> Void
    let toggle: (AyuVoiceEffectsToggle, Bool) -> Void
    let band: (AyuVoiceEffectsBand) -> Void
    let language: () -> Void
    let words: () -> Void

    init(selectPreset: @escaping (AyuGramVoicePreset) -> Void, toggle: @escaping (AyuVoiceEffectsToggle, Bool) -> Void, band: @escaping (AyuVoiceEffectsBand) -> Void, language: @escaping () -> Void, words: @escaping () -> Void) {
        self.selectPreset = selectPreset
        self.toggle = toggle
        self.band = band
        self.language = language
        self.words = words
    }
}

private enum AyuVoiceEffectsEntry: ItemListNodeEntry {
    case header(id: Int, section: AyuVoiceEffectsSection, text: String)
    case preset(id: Int, preset: AyuGramVoicePreset, title: String, selected: Bool)
    case toggle(id: Int, section: AyuVoiceEffectsSection, key: AyuVoiceEffectsToggle, symbol: String, color: UIColor, title: String, subtitle: String?, value: Bool)
    case band(id: Int, band: AyuVoiceEffectsBand, title: String, label: String)
    case action(id: Int, section: AyuVoiceEffectsSection, isLanguage: Bool, title: String, label: String)
    case footer(id: Int, section: AyuVoiceEffectsSection, text: String)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _), let .toggle(_, section, _, _, _, _, _, _), let .action(_, section, _, _, _), let .footer(_, section, _):
            return section.rawValue
        case .preset:
            return AyuVoiceEffectsSection.voice.rawValue
        case .band:
            return AyuVoiceEffectsSection.equalizer.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case let .header(id, _, _), let .preset(id, _, _, _), let .toggle(id, _, _, _, _, _, _, _), let .band(id, _, _, _), let .action(id, _, _, _, _), let .footer(id, _, _):
            return id
        }
    }

    static func ==(lhs: AyuVoiceEffectsEntry, rhs: AyuVoiceEffectsEntry) -> Bool {
        switch lhs {
        case let .header(id, _, text):
            if case let .header(rid, _, rtext) = rhs {
                return id == rid && text == rtext
            }
        case let .preset(id, _, title, selected):
            if case let .preset(rid, _, rtitle, rselected) = rhs {
                return id == rid && title == rtitle && selected == rselected
            }
        case let .toggle(id, _, _, _, _, title, subtitle, value):
            if case let .toggle(rid, _, _, _, _, rtitle, rsubtitle, rvalue) = rhs {
                return id == rid && title == rtitle && subtitle == rsubtitle && value == rvalue
            }
        case let .band(id, _, title, label):
            if case let .band(rid, _, rtitle, rlabel) = rhs {
                return id == rid && title == rtitle && label == rlabel
            }
        case let .action(id, _, _, title, label):
            if case let .action(rid, _, _, rtitle, rlabel) = rhs {
                return id == rid && title == rtitle && label == rlabel
            }
        case let .footer(id, _, text):
            if case let .footer(rid, _, rtext) = rhs {
                return id == rid && text == rtext
            }
        }
        return false
    }

    static func <(lhs: AyuVoiceEffectsEntry, rhs: AyuVoiceEffectsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuVoiceEffectsArguments
        switch self {
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .preset(_, preset, title, selected):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: selected ? "✓" : "", sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                arguments.selectPreset(preset)
            })
        case let .toggle(_, _, key, symbol, color, title, subtitle, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon(symbol, color: color), title: title, text: subtitle, value: value, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(key, value)
            })
        case let .band(_, band, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.band(band)
            })
        case let .action(_, _, isLanguage, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                if isLanguage {
                    arguments.language()
                } else {
                    arguments.words()
                }
            })
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func ayuVoiceGainLabel(_ value: Int32, locale: String) -> String {
    if value == 0 {
        return i18n("Ayu.VoiceFx.Gain.Zero", locale)
    }
    return i18n("Ayu.VoiceFx.Gain.Value", locale, (value > 0 ? "+" : "") + "\(value)")
}

private func ayuVoiceEffectsEntries(data: PresentationData, settings: AyuGramVoiceEffectsSettings) -> [AyuVoiceEffectsEntry] {
    let locale = data.strings.baseLanguageCode
    func s(_ key: String) -> String {
        return i18n(key, locale)
    }
    var entries: [AyuVoiceEffectsEntry] = []

    entries.append(.header(id: 0, section: .voice, text: s("Ayu.VoiceFx.VoiceHeader")))
    for preset in AyuGramVoicePreset.allCases {
        entries.append(.preset(id: 1 + Int(preset.rawValue), preset: preset, title: s(preset.titleKey), selected: settings.voicePreset == preset))
    }
    entries.append(.toggle(id: 20, section: .voice, key: .robot, symbol: "cpu", color: AyuGramRowColor.gray, title: s("Ayu.VoiceFx.Robot"), subtitle: s("Ayu.VoiceFx.RobotInfo"), value: settings.robot))
    entries.append(.footer(id: 21, section: .voice, text: s("Ayu.VoiceFx.VoiceFooter")))

    entries.append(.toggle(id: 30, section: .equalizer, key: .equalizer, symbol: "slider.vertical.3", color: AyuGramRowColor.blue, title: s("Ayu.VoiceFx.Equalizer"), subtitle: s("Ayu.VoiceFx.EqualizerInfo"), value: settings.equalizer))
    if settings.equalizer {
        for band in [AyuVoiceEffectsBand.bass, .mid, .treble] {
            entries.append(.band(id: 31 + band.rawValue, band: band, title: s(band.titleKey), label: ayuVoiceGainLabel(band.value(settings), locale: locale)))
        }
    }

    entries.append(.toggle(id: 40, section: .bleep, key: .bleep, symbol: "mouth.fill", color: AyuGramRowColor.red, title: s("Ayu.VoiceFx.Bleep"), subtitle: s("Ayu.VoiceFx.BleepInfo"), value: settings.bleep))
    if settings.bleep {
        entries.append(.action(id: 41, section: .bleep, isLanguage: true, title: s("Ayu.VoiceFx.Language"), label: s(settings.language.titleKey)))
        let count = settings.customWords.count
        entries.append(.action(id: 42, section: .bleep, isLanguage: false, title: s("Ayu.VoiceFx.Words"), label: count == 0 ? s("Ayu.VoiceFx.WordsNone") : "\(count)"))
    }
    entries.append(.footer(id: 43, section: .bleep, text: s("Ayu.VoiceFx.BleepFooter")))

    entries.append(.toggle(id: 50, section: .preview, key: .preview, symbol: "play.circle.fill", color: AyuGramRowColor.green, title: s("Ayu.VoiceFx.Preview"), subtitle: s("Ayu.VoiceFx.PreviewInfo"), value: settings.previewBeforeSending))
    entries.append(.footer(id: 51, section: .preview, text: s("Ayu.VoiceFx.PreviewFooter")))
    return entries
}

public func ayuGramVoiceEffectsController(context: AccountContext) -> ViewController {
    var presentImpl: ((ViewController) -> Void)?

    let changes = Signal<Int, NoError> { subscriber in
        subscriber.putNext(0)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramVoiceEffectsSettings.didChange, object: nil, queue: .main) { _ in
            subscriber.putNext(0)
        }
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    let showNotice: (String) -> Void = { key in
        let data = context.sharedContext.currentPresentationData.with { $0 }
        presentImpl?(UndoOverlayController(presentationData: data, content: .info(title: nil, text: i18n(key, data.strings.baseLanguageCode), timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }))
    }

    let arguments = AyuVoiceEffectsArguments(selectPreset: { preset in
        AyuGramVoiceEffectsSettings.update { $0.preset = preset.rawValue }
    }, toggle: { key, value in
        switch key {
        case .robot:
            AyuGramVoiceEffectsSettings.update { $0.robot = value }
        case .equalizer:
            AyuGramVoiceEffectsSettings.update { $0.equalizer = value }
        case .preview:
            AyuGramVoiceEffectsSettings.update { $0.previewBeforeSending = value }
        case .bleep:
            AyuGramVoiceEffectsSettings.update { $0.bleep = value }
            if value {
                let check: (SFSpeechRecognizerAuthorizationStatus) -> Void = { status in
                    Queue.mainQueue().async {
                        if status != .authorized {
                            AyuGramVoiceEffectsSettings.update { $0.bleep = false }
                            showNotice("Ayu.VoiceFx.Notice.NotAllowed")
                            return
                        }
                        let identifier = AyuGramVoiceEffectsSettings.current.language.localeIdentifier
                        if let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)), recognizer.supportsOnDeviceRecognition {
                            return
                        }
                        showNotice("Ayu.VoiceFx.Notice.NoOffline")
                    }
                }
                let status = SFSpeechRecognizer.authorizationStatus()
                if status == .notDetermined {
                    SFSpeechRecognizer.requestAuthorization(check)
                } else {
                    check(status)
                }
            }
        }
    }, band: { band in
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        let current = band.value(AyuGramVoiceEffectsSettings.current)
        let sheet = ActionSheetController(presentationData: data)
        var items: [ActionSheetItem] = []
        for step in AyuGramVoiceEffectsSettings.gainSteps.reversed() {
            items.append(ActionSheetButtonItem(title: (step == current ? "✓ " : "") + ayuVoiceGainLabel(step, locale: locale), color: .accent, action: { [weak sheet] in
                sheet?.dismissAnimated()
                AyuGramVoiceEffectsSettings.update {
                    switch band {
                    case .bass:
                        $0.bass = step
                    case .mid:
                        $0.mid = step
                    case .treble:
                        $0.treble = step
                    }
                }
            }))
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: [ActionSheetTextItem(title: i18n(band.titleKey, locale))] + items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: data.strings.Common_Cancel, color: .accent, action: { [weak sheet] in sheet?.dismissAnimated() })])
        ])
        presentImpl?(sheet)
    }, language: {
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        let current = AyuGramVoiceEffectsSettings.current.language
        let sheet = ActionSheetController(presentationData: data)
        var items: [ActionSheetItem] = []
        for language in AyuGramBleepLanguage.allCases {
            items.append(ActionSheetButtonItem(title: (language == current ? "✓ " : "") + i18n(language.titleKey, locale), color: .accent, action: { [weak sheet] in
                sheet?.dismissAnimated()
                AyuGramVoiceEffectsSettings.update { $0.bleepLanguage = language.rawValue }
                if let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.localeIdentifier)), recognizer.supportsOnDeviceRecognition {
                    return
                }
                showNotice("Ayu.VoiceFx.Notice.NoOffline")
            }))
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: data.strings.Common_Cancel, color: .accent, action: { [weak sheet] in sheet?.dismissAnimated() })])
        ])
        presentImpl?(sheet)
    }, words: {
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        presentImpl?(promptController(context: context, text: i18n("Ayu.VoiceFx.WordsPrompt", locale), value: AyuGramVoiceEffectsSettings.current.bleepWords, placeholder: i18n("Ayu.VoiceFx.WordsPlaceholder", locale), characterLimit: 2000, apply: { value in
            if let value {
                AyuGramVoiceEffectsSettings.update { $0.bleepWords = value }
            }
        }))
    })

    let signal = combineLatest(context.sharedContext.presentationData, changes)
    |> deliverOnMainQueue
    |> map { data, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let state = ItemListControllerState(presentationData: ItemListPresentationData(data), title: .text(i18n("Ayu.VoiceFx.Title", data.strings.baseLanguageCode)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: data.strings.Common_Back))
        return (state, (ItemListNodeState(presentationData: ItemListPresentationData(data), entries: ayuVoiceEffectsEntries(data: data, settings: AyuGramVoiceEffectsSettings.current), style: .blocks), arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    return controller
}
